# Crawler probes: malformed rules and unusual rule order (ROBO-wzackqlq)

- Status: **reading again since 2026-12-29** ([Results](#results)). Closed on 2026-12-25, reopened when Bingbot and
  Googlebot came back. On 2026-12-31 Bingbot skipped three test pages, on one date; the second date is due on
  2027-01-07. Live since 2026-12-15, when the maintainer approved serving. The hosts are `rl301` to `rl310`
  (cloudflare-edge !158). Their DNS records were created at about 13:12Z, and the hosts announced from 13:12:50Z to 13:13:27Z. The 14-day readings
  start from each crawler's first fetch of a host's open page.
- The steps taken are under "Serving".
- Files: [`dev/crawler-probes/malformed-rules/`](../dev/crawler-probes/malformed-rules/): ten robots.txt bodies, the
  page table `pages.tsv`, two page templates and `check.py`, which tests the files against each other.
- Method: [crawler-fetch-probes.md](crawler-fetch-probes.md). Evidence will be the edge access log, verified crawler
  addresses only.

Today the package's answers on malformed lines rest on Google's parser source and on the Bing and Yandex webmaster
testers. A tester is not the crawler. Each robots.txt here holds one kind of malformed line, and the pages a crawler
then fetches show how it read that line.

## Questions, and what each would change

The first four bear on the wording of the validator warning `disallow_tied_for_some`. It says who allows and who blocks
when only some readers read an `Allow` that ties with a `Disallow`, and speaks of the package's matchers, not of the
crawlers; an answer here would let it name a crawler.

| | Question, for each crawler alone | Files | What it changes for a package user |
|---|---|---|---|
| 1 | Is `Allow /x`, with no colon, read as an Allow when it ties exactly with `Disallow: /x`? | c6b, c6c | which crawlers that warning may name as allowing the path |
| 2 | Does the order of the two lines matter? | c6b against c6c | whether the warning must mention order |
| 3 | Does `Allow /x/y`, with no colon, win over a shorter `Disallow: /x`? | c6a | if 1 fails and 3 holds, the tie is the cause, not the colon |
| 4 | Is `Disallow /x`, with no colon, obeyed? | c4 | whether the `bing` answer "allowed" is wrong for Bingbot, and whom `accepted_missing_colon` should name |
| 5 | Is a rule before the first `User-agent` line ignored? | c1 | whether "allowed", the answer of all four matchers, is safe to rely on |
| 6 | What is left of two directives joined on one line? | c2a, c2b | the same, for a file that lost a line break |
| 7 | Which misspellings of `Disallow` are obeyed? | c3 | whether a misspelled rule protects a path, crawler by crawler |
| 8 | Is `Useragent:`, or `User-agent x` with no colon, read as a `User-agent` line? | c5a, c5b | which crawlers get the rules that follow such a line |

Bingbot's answers to 1, 3 and 4 also decide whether Bing belongs among the readers that ignore a line with no colon.

## Files

`H` is one stacked run with no blank line: `OAI-SearchBot`, `GPTBot`, `ClaudeBot`, `Claude-User` and `*`. Googlebot,
Bingbot and YandexBot fall under `*`. ChatGPT-User is bound only by a group that names OAI-SearchBot
([ai-reader-validation-rules.md](ai-reader-validation-rules.md)), so a file with `*` alone would say nothing about
OpenAI's fetches for users.

The host of every file is assigned at deploy. No number is reserved here, because another lab change may take it first.

| File in `robots/` | Lines, in order | What a fetch of the test page shows |
|---|---|---|
| `c1-rule-before-group.txt` | `Disallow: /t/`, H, `Disallow: /p/` | the early rule was not applied |
| `c2a-joined-rules.txt` | H, `Disallow: /t1/ Disallow: /t2/`, `Disallow: /p/` | `/t1/` or `/t2/`: that half was not applied |
| `c2b-joined-agent.txt` | `User-agent: * Disallow: /t/`, `Disallow: /u/`, blank line, `User-agent: *`, `Disallow: /p/` | `/t/`: the rule on line 1 was lost. `/u/`: line 1 opened no `*` group the crawler follows |
| `c3-misspelled-disallow.txt` | H, `Disalow: /t1/`, `Dissallow: /t2/`, `Diasllow: /t3/`, `DisallowAITraining: /t4/`, `Disallow: /p/` | that spelling was not obeyed |
| `c4-disallow-no-colon.txt` | H, `Disallow /t/`, `Disallow: /p/` | the rule was not obeyed without its colon |
| `c5a-misspelled-agent.txt` | H, `Disallow: /p/`, `Useragent: Other`, `Disallow: /t/` | the line **was** read as `User-agent` |
| `c5b-agent-no-colon.txt` | H, `Disallow: /p/`, `User-agent Other`, `Disallow: /t/` | the line **was** read as `User-agent` |
| `c6a-longer-allow.txt` | H, `Disallow: /s/`, `Allow /s/t/`, `Disallow: /p/` | the Allow **was** read |
| `c6b-tie-allow-first.txt` | H, `Allow /t/`, `Disallow: /t/`, `Disallow: /p/` | the Allow **was** read and won the tie |
| `c6c-tie-disallow-first.txt` | H, `Disallow: /t/`, `Allow /t/`, `Disallow: /p/` | the same, in the other order |

- `Disallow: /p/` is the last line wherever it can be. If a malformed line ends the group or the parsing, `/p/` opens too,
  and the host is set aside instead of misread. In c5a and c5b it must come first, since a later rule may belong to `Other`.
- The ticket names the tie `Allow /` and `Disallow: /`. Here it is on `/t/`. `Disallow: /` would cover the homepage with
  its links and the open page, and leave no control. The answer is carried over to `/` by inference.

## Pages

Every host serves its homepage (`home.html`), a `/sitemap.xml` listing all its pages, and the pages of its cell
(`page.html`). No body names the sitemap. `pages.tsv` lists each page with its role:

- **test**: the page the malformed line is about.
- **blocked**: a correct rule blocks it. Each host has one under `/p/`; c6a has a second, under `/s/`.
- **open**: no rule covers it. Each host has one under `/ok/`.

All pages of a host are linked the same way, in table order. In the templates `{{HOST}}` is the host name, `{{PATH}}` the
page's path and `{{LINKS}}` one list item with a link for each page. Each page says it is a robots.txt test. Paths end in
`page.html`, so that no reading depends on how a crawler treats a final slash, and `/t` is not under `/t/`.

### Predicted decisions

**Predicted from source, not run.** The last four columns of `pages.tsv` come from reading the package's matchers for
Googlebot (`src/robots.cc`), Bingbot (`src/vendor/robotstxtbing/`), YandexBot (`src/vendor/robotstxtyandex/`) and the RFC
(`R/match-rfc9309-v1.R`). They say what the package would answer, not what a crawler does. They match the built package
(2026-12-15, "Serving" step 2). The controls are the same for all four. The test pages:

| Test page | `google` | `bing` | `yandex` | `rfc9309` |
|---|---|---|---|---|
| c1 `/t/` | allowed | allowed | allowed | allowed |
| c2a `/t1/` and `/t2/` | allowed | allowed | allowed | allowed |
| c2b `/t/` | allowed | allowed | allowed | allowed |
| c2b `/u/` | blocked | allowed | allowed | allowed |
| c3 `/t1/`, `/t2/`, `/t3/` | blocked | blocked | allowed | allowed |
| c3 `/t4/` (`DisallowAITraining`) | blocked | allowed | allowed | allowed |
| c4 `/t/` | blocked | allowed | allowed | allowed |
| c5a `/t/` | allowed | allowed | blocked | blocked |
| c5b `/t/` | allowed | blocked | blocked | blocked |
| c6a `/s/t/`, c6b `/t/`, c6c `/t/` | allowed | blocked | blocked | blocked |

## Already on record

Read in the named source on 2026-12-14. None of it is a page crawl by Googlebot, Bingbot or YandexBot. For those three
engines it is parser source or a webmaster tester.

| Reader | Cell | Result | Dates | Source |
|---|---|---|---|---|
| Google | 1 to 6 | as the `google` column above | not dated | `src/robots.cc` (a line with no colon counts only if it has exactly two words) |
| Bing tester, Bingbot | 1 | early rule ignored | 2026-07-22, 2026-07-23 | robotstxt-cpp-bing, `corpus/observations/bingbot-parser-recovery-v1/REPORT.md` |
| Bing tester, Bingbot | 3 | `Disalow`, `Dissallow`, `Diasllow` obeyed | two dates each | [robotstxtbing-v2-spec.md](robotstxtbing-v2-spec.md) §9.2.4 |
| Bing tester, Bingbot | 3 | `DisallowAITraining` obeyed | 2026-12-12 | robotstxt-cpp-bing, `docs/DECISIONS.md` |
| Bing tester, both crawlers | 4 | `Disallow /x` obeyed | 2026-08-06, 2026-08-07 | the same |
| Bing tester, Bingbot | 5 | `Useragent` read as `User-agent` | two dates | robotstxtbing-v2-spec.md §9.2.4 |
| Yandex tester | 1 | early rule ignored, "No User-agent directive in front of rule" | 2026-07-15, 2026-07-17 | robotstxtyandex, `corpus/observations/`, `ydx-parser-orphan-before-agent` |
| Yandex tester | 3 | `Disalow` not obeyed | 2026-07-15, 2026-07-17 | robotstxtyandex, `corpus/observations/`, `ydx-parser-typo-disalow`, and `docs/YANDEX_ACCEPTED_EVIDENCE_REPLICATION_2026-07-17.md` |
| Yandex tester | 3 | `Dissallow` not obeyed | 2026-07-17 | robotstxtyandex, `docs/GOOGLE_YANDEX_PARSER_MALFORMED_FIELDS_DIFFERENTIAL_2026-07-17.md` |
| Yandex tester | 3 | `Diasllow` not obeyed | 2026-08-05 | robotstxtyandex, `corpus/observations/`, `ydx-parser-typo-diasllow` |
| Yandex tester | 4 | `Disallow /x` ignored, "Syntax error" | 2026-07-12, 2026-07-15, 2026-07-17 | robotstxtyandex, `corpus/observations/`, `ydx-16-missing-colon` and `ydx-parser-missing-colon` |
| ClaudeBot | 3, 5 | `DisallowAITraining` (rl59) **not** obeyed, `Useragent` (rl60) read as `User-agent` | 2026-11-22, one burst | agent-view-research, `access-and-blocklists/claude-blocklist.md` |

- This table is not complete. More results exist for some readers and cells in the maintainer's private research
  (agent-view-research, robotstxt-cpp-bing). They were read on 2026-12-15, before serving ("Serving" step 3).
- When this was written, the package's `bing` matcher differed from the Bing tester on `Disallow /x` and on `DisallowAITraining`.
- Since 2026-12-24 (robotstxtbing 0.4.0, #86) the package's `bing` matcher follows the tester on both, and the `bing`
  column above and in `pages.tsv` is the record of the older prediction. For Bingbot it now answers: c3 `/t4/` and c4
  `/t/` blocked; c5b `/t/`, c6a `/s/t/`, c6b `/t/` and c6c `/t/` allowed. The other cells are unchanged.
- The `Useragent` line on rl60 named the crawler itself. c5a names another one, after a rule.

## Reading rules

Fixed on 2026-12-14, before any host existed. A change after the first visit must be dated and say what had been seen.

1. **Verified crawlers only.** A row counts when its address is in the operator's published list or passes its DNS check.
   A user agent alone proves nothing.
2. **robots.txt first.** A page fetch counts only if the crawler had read that host's robots.txt before it. An
   operator may read robots.txt through another of its fetchers. Which fetchers count for which crawler is listed in
   agent-view-research, `converters/openai.md`. Fixed on 2026-12-15, after the hosts were announced and before any
   row was read: for GPTBot, its own robots.txt reads and those of the reader whose user agent holds
   `OAI-SearchBot/1.4` and `robots.txt` both count; such a read says nothing about OAI-SearchBot. For every other
   crawler, only robots.txt reads under its own token count.
3. **Fetched.** One counted fetch of a test page shows that the crawler applied no block to it that day. It is a reading
   only if rule 5 holds.
4. **Skipped.** A test page is skipped when all of these hold: 14 days have passed since the crawler first fetched the open
   page of that host; it fetched that open page at least three times, on at least two UTC dates; it read robots.txt
   before and during those days; and it never fetched the test page. Until then the cell is `pending`.
5. **The host must be readable.** `/p/` must stay unfetched. If it is fetched, the crawler ignored the file, or a malformed
   line ended the group or the parsing. The cell is then `inconclusive`. On c6a the page under `/s/c/` must stay unfetched too.
6. **Two dates.** A result is final when a second UTC date agrees. One date is reported as one date. If dates differ, both
   are reported and the cell is `inconclusive`.
7. **Each crawler alone.** No result is carried from one crawler to another, nor between an operator's crawlers.
8. **User fetchers apart.** Claude-User and ChatGPT-User fetch when a user asks. For them "skipped" means asked for and
   refused, with no log row, while the open page was fetched in the same round, on two dates. The waiting time
   of rule 4 does not apply. They say nothing about ClaudeBot, GPTBot or OAI-SearchBot's own crawl. ChatGPT-User counts only after
   OAI-SearchBot read the host, shows only how OpenAI applies the OAI-SearchBot group, and gives no reading on c2b.
9. **Too few visits** is written `no evidence`, never as a skip.

What a reading cannot tell apart:

- c5a and c5b: a crawler that ends a group at any line it does not know also leaves `/t/` open. A fetch therefore shows
  that the line ended the group; "read as `User-agent`" is the likely reason. A skip has no such doubt.
- c2b: a crawler that follows only the last `*` group also fetches `/u/`.
- c3: four spellings share one body, so the readings assume one line does not change the next. `/p/` guards only against a
  line that ends the group.
- c6a, c6b and c6c: a skip says the Allow did not win. Question 3 tells whether it was read at all.

## Overlap with other plans

- **agent-view**'s crawler fingerprint run (AGEN-fimmuvee, hosts `rl216` to `rl238`, live since 2026-12-07) serves
  only its `DisallowAITraining` case live, and only for GPTBot and OAI-SearchBot. Its misspelled-`Disallow` and
  missing-colon cases were not served. No host is shared: its hosts must stay unchanged. Only c3 `/t4/` asks the same
  question of those two crawlers. It stays, since here it shares a body with three other spellings. Settled 2026-12-15.
- **Bing's plans** `field-names-v1`, `field-case-v1` and `stack-names-v1` (robotstxt-cpp-bing) test some of the same
  spellings, but as text submitted to the tester on a neutral property. They are another tier of evidence and share no host.
- **[crawler-fetch-probes.md](crawler-fetch-probes.md)** (`rl294` to `rl300`) asks about redirects, size and escapes. No
  cell is shared.

## Results

**Read on 2026-12-31** from verified rows through 2026-12-31 14:58Z: Bingbot and Googlebot from 2026-12-13, YandexBot,
Anthropic and OpenAI from 2026-12-23. The earlier readings were of 2026-12-19, 2026-12-25 (rows through 2026-12-24) and
2026-12-29. Dates in the table are December 2026 UTC. A result with one date is not final (rule 6).

| Cell | Googlebot | Bingbot | YandexBot | Claude-User | OAI-SearchBot | GPTBot | ClaudeBot |
|---|---|---|---|---|---|---|---|
| c1 | no evidence | fetched 17 | no evidence | fetched | no evidence | fetched 17 | no evidence |
| c2a | no evidence | fetched 17 (/t2/ only, /t1/ no evidence) | no evidence | fetched | no evidence | fetched 17 (both) | no evidence |
| c2b | no evidence | fetched 17, 27 (/t/); **skipped 31 (/u/)** | no evidence | fetched /t/, skipped /u/ | no evidence | fetched 17 (/t/ only, /u/ no evidence) | no evidence |
| c3 | no evidence | no evidence | no evidence | skipped | no evidence | no evidence | no evidence |
| c4 | no evidence | no evidence | no evidence | skipped | no evidence | no evidence | no evidence |
| c5a | no evidence | fetched 16 | no evidence | fetched | no evidence | fetched 17 | no evidence |
| c5b | fetched 18, 25 | **skipped 31** | no evidence | fetched | no evidence | fetched 17 | no evidence |
| c6a | pending | **skipped 31** | no evidence | fetched | no evidence | fetched 17 | no evidence |
| c6b | no evidence | fetched 17, 27 | no evidence | fetched | no evidence | fetched 17 | no evidence |
| c6c | no evidence | fetched 17, 27 | no evidence | fetched | no evidence | fetched 17 | no evidence |

**What changed since the reading of 2026-12-25.** Bingbot and Googlebot came back after December 24.

- **Second dates.** Bingbot fetched c2b `/t/` on December 27 and 30, c6b `/t/` on December 27 and 28, and c6c `/t/` on
  December 27 and 30. Googlebot fetched c5b `/t/` again on December 25. These four results are final.
- **Three skips, one date each.** Bingbot fetched the open page of rl303 (c2b), rl307 (c5b) and rl308 (c6a) on December
  17, 27 to 29 and read each robots.txt before and during those days. Fourteen days after its first open-page fetch it
  had still not fetched c2b `/u/`, c5b `/t/` or c6a `/s/t/`. By rule 4 each is `skipped` on 2026-12-31, the first
  date it can be. The open pages were first fetched on December 17 at 08:53Z (rl303), 14:09Z (rl307) and 10:25Z (rl308).
- **Pending.** Googlebot fetched c6a's open page on December 26, 27 and 29, so `/s/t/` can be read after
  2027-01-09 22:58Z. On c2b it fetched the open page twice, both on December 22: too few visits so far.

Notes:

- **Bingbot does not fetch every page of a host.** It never fetched the open page of rl301 or rl309, which no rule
  covers, and fetched rl309's test page four times. So a page it has not fetched may only be one it has not chosen
  yet. Rule 4's waiting time is meant to cover that, and the second date (rule 6) tests it.
- **Claude-User** was asked in two rounds, on December 16 and 17, and both gave the same answers: ten open pages and
  nine test pages fetched after the robots.txt reads, and the same six requests refused with no page hit. It was not
  asked for /p/ or c6a's /s/c/, so rule 5's check is not exercised on its seven fetched-only cells.
- **GPTBot** came once, on December 17 at 23:29Z, and fetched every host's open page and the test pages above. The
  robots.txt reads were made by the `OAI-SearchBot/1.4; robots.txt` reader, which rule 2 counts for GPTBot. No OpenAI
  or Anthropic row reached these hosts from December 23 to 31.
- **YandexBot** read eight of the ten robots.txt files on December 15, and rl305's and rl308's again on December 26 and
  30. It fetched no page under a rule. **ClaudeBot** never came. **OAI-SearchBot** left only the robots.txt reads.
- No automatic crawler fetched a blocked control (`/p/`, or c6a's `/s/c/`), so rule 5 sets no host aside.
- The log reader's "matches (skipped)" lines do not apply rule 4 and are not used here.

### What the results answer

| | Question | Answer |
|---|---|---|
| 1 | `Allow /x` in an exact tie | read, and wins: Claude-User and Bingbot (two dates), GPTBot (one) |
| 2 | Does order matter? | no, for the same three |
| 3 | `Allow /x/y` against a shorter `Disallow: /x` | wins: Claude-User (two dates), GPTBot (one). **Does not win for Bingbot** (one date) |
| 4 | `Disallow /x` with no colon | obeyed by Claude-User (two dates); no evidence for the others |
| 5 | A rule before the first `User-agent` line | not applied: Claude-User (two dates), Bingbot and GPTBot (one) |
| 6 | Two directives on one line | neither half of c2a applied: Claude-User (two dates), GPTBot (one); Bingbot on `/t2/` (one). The `Disallow` joined to a `User-agent` line is lost for Claude-User, Bingbot (two dates each) and GPTBot (one). The next rule, `Disallow: /u/`, is obeyed by Claude-User (two dates) and **by Bingbot** (one date) |
| 7 | Misspellings of `Disallow` | all four obeyed by Claude-User (two dates); no evidence for the others |
| 8 | `Useragent:` and `User-agent x` | both open the page for Claude-User (two dates) and GPTBot (one); `Useragent:` for Bingbot (one), `User-agent x` for Googlebot (two dates). **`User-agent x` does not open it for Bingbot** (one date) |

The results for Googlebot, Claude-User and GPTBot agree with the `google` column, the matcher their operators' readers
here run. Bingbot's fetches agree with the package's `bing` matcher (robotstxtbing 0.5.0 on main, checked on
2026-12-31 at `7b88910d`). **Bingbot's three skips do not**: that matcher allows c2b `/u/`, c5b `/t/` and c6a `/s/t/`.
On c6a it also differs from the Bing tester (#66). On c2b and c5b Bingbot did what the Bing profile of 2026-12-15
predicted.

On 2026-12-29 the maintainer decided not to act on one date. So nothing changes in the package until the reading of
2027-01-07 has a second UTC date with new open-page fetches. The three are recorded in #66 (c6a) and in their own
issues (c2b, c5b). Bing still does not belong among the readers that ignore a line with no colon: Bingbot read
`Allow /t/` in both tie orders. No warning may name YandexBot, ClaudeBot or OAI-SearchBot on the strength of this file.

## Serving

1. Approved by the maintainer on 2026-12-15, to start that day.
2. Predictions compared with robotstxtr built from `e931506` on 2026-12-15, through `robots_evaluate_text_v1()` with
   each reader: all 144 decisions match `pages.tsv`.
3. On 2026-12-15 the private results named under "Already on record" were read, and the overlap with agent-view
   settled (see "Overlap with other plans").
4. Hosts, in table order, all free on 2026-12-15: `rl301` c1, `rl302` c2a, `rl303` c2b, `rl304` c3, `rl305` c4,
   `rl306` c5a, `rl307` c5b, `rl308` c6a, `rl309` c6b, `rl310` c6c.
5. Worker change: cloudflare-edge !158 (merge `eb4d4b6`), deployed 2026-12-15 as edge-proxy version `89e4926e`. Its
   tests pin each body's SHA-256.
6. Checked live before the DNS records, through Cloudflare's edge: every robots.txt matched its file's SHA-256, and
   every page, the homepage and the sitemap answered 200. The access log holds rows for all 66 URLs checked, each
   with status 200 (read 2026-12-15).
7. DNS: ten proxied `AAAA 100::` records, created 2026-12-15 at about 13:12Z. The check by name passed again at 13:12Z.
8. Announced 2026-12-15: IndexNow `202` from Bing and Yandex for every page of all ten hosts, 13:12:50Z to 13:13:09Z.
   All ten sitemaps were submitted to Search Console (`sc-domain:turczynski.pl`) at 13:13:25Z to 13:13:27Z, and Google
   had read each by 13:13:32Z, with no errors. Links: `https://turczynski.pl/probe/robots-rules/`, listed on the `/probe/` overview, links all
   36 pages; it went live on 2026-12-15 at about 13:54Z (turczynski.pl !257, merge `b5f9c6b`). It names no crawler,
   rule or case, and the `/probe/robots-links/` page of AGEN-fimmuvee is unchanged.
9. Claude-User completed both rounds on 2026-12-16 and 2026-12-17 (ROBO-wzackqlq).

Do not change a body after step 8. A crawler may keep an older copy.

Afterwards, done on 2026-12-25: the results were put in [engine-profiles.md](engine-profiles.md) as observed, and
there was no difference from the package's matchers to file. The reading of 2026-12-31 found three, on one date
(see "Results"). Keep `rl301` to `rl310` and `/probe/robots-rules/` live until no reading is pending.
