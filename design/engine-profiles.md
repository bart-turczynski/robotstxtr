# robotstxtr engine profiles — robots.txt status-policy, matchers, limits

- Status: Accepted (governed by sitemapr ADR-009 "Per-engine validation profiles")
- Date: 2026-07-16 (accepted 2026-07-17)
- PRD scope: the version-scope amendment this requires is recorded in `design/PRD.md`
  §13 (Amendment A) — ruleset-aware, versioned entry points added alongside the pinned
  v1 surface (PRD §3: robotstxtr validates robots.txt syntax and structure for the
  Google-compatible profile, and is still not an authoring tool or a crawler; this doc adds
  no per-engine validator scope).
- Owns: the `robots_policy_ruleset` and `matcher_backend` value sets, the neutral fetch-outcome
  contract, per-engine status→policy, user-agent group selection, current policy/matcher limits, and
  the `safety_level` value set and what each level may do (§3a; ADR 0001).
  sitemapr owns the sitemap rules and the findings contract.

Provenance tags (ADR-009 §0): executable = `documented` / `inherited_protocol` / `application_choice`;
diagnostic = `inferred` / `documentation_gap` / `documentation_conflict` / `advisory`. Current guidance
supersedes historical. **A `documented` tag marks a cell the source states; selecting one behavior
among several the source merely permits (an RFC `MAY`) is an `application_choice`, even though the
permission itself is documented.** Every cell carries exactly one tag and a source (§10).
robotstxtr adds one executable tag, `observed`: no source states it, but a dated live probe saw the
engine do it, and the cell cites that probe (§3, `empty_authority`; ROBO-mqsxyqkl).

---

## 1. Scope and non-goals

**In scope:** map a completed fetch (or supplied body) to a robots decision for a selected
`robots_policy_ruleset`, and — when a `matcher_backend` is available — match a URL against the parsed
body for the selected product token.

**Non-goals (this release):**
- **Per-engine content / grammar validation** (unsupported/typo/unknown directives, the
  parsing-error catalog). robotstxtr validates syntax and structure for the Google-compatible profile
  only; this doc's per-engine policy work adds no validator scope (PRD §3; ADR-009 §8). §8 rule-count/line-length/typo items
  are future-validator reference only; nothing there executes.
- <a id="bing-policy"></a>**Bing robots policy** — no current Bing primary source publishes a robots.txt status/redirect/
  network table or an RFC-9309 conformance claim. Every Bing status/redirect cell is
  `documentation_gap`, not synthesized from RFC, except one that was observed: a chain of more than
  ten redirects (§3). A product may opt into an explicit `assumed_rfc9309`
  application policy, never presented as `bing`.
- **Crawler lifecycle emulation** (cache TTL, 30-day grace, last-known-good). Stateless; lifecycle-
  dependent cells resolve to `context_required` (§4).

<a id="neutral-fetch"></a>

## 2. Neutral fetch outcome contract (L0 — engine-agnostic)

L0 applies caller acquisition + safety limits only (never engine parse limits — those are L1) and
records a neutral fact record plus one `evidence_status`.

**Neutral fact record (all fields required; `NA` where not applicable):**
`source_kind` (`fetched` | `supplied` | `local`), `requested_url`, `effective_url`, `redirect_hops`
(ordered list of `{from_url, status, location_target}`, so cross-authority hops are directly
auditable), `redirect_count`, `terminal_redirect_reason` (`none` | `over_budget` | `no_location` |
`loop` | `non_http_target` | `downgrade` | `empty_authority`), `final_http_status`,
`location_header` (on a terminal redirect), `body_present` (bool), `observed_bytes`, `stored_bytes`, `body_truncated`,
`transport_error_kind` (`timeout` | `tls_error` | `network_error`), `safety_block_reason` (a **closed, stable enum**; any future safety
reason requires a versioned schema addition), `termination_reason` (`none` | `deadline` | `ceiling`).

`safety_block_reason` values. Schema revision `2026-08-25.1` published the code set of robotstxtr's
own guard (`R/ssrf.R`, removed): `loopback`, `private`, `link-local`, `cloud-metadata`, `shared`,
`unspecified`, `this-network`, `ipv4-mapped`, `ipv4-translated`, `ipv4-compatible`, `nat64`, `6to4`,
`teredo`, `isatap`, `malformed-address`, `numeric-literal`, `scheme` (to which `non_http_target`
maps), PLUS `https_downgrade` (ssrfr's `downgrade`). Schema revision `2026-11-05.1` (ROBO-jbralthm,
the switch to `ssrfr`) adds the refusals ssrfr makes that the old guard did not: `userinfo` (a redirect
`Location` carrying credentials), `port` (port 0), `parse` (a URL the WHATWG and libcurl parsers
read differently, a zoned IPv6 literal, an invalid `xn--` label), `multicast` and `reserved`. Schema
revision `2026-12-29.1` adds `redirect-body`, a reason code of a coming ssrfr: a redirect refused
because the request's body cannot go along. robotstxtr sends only `GET` without a body, so no fetch
of its own gets it. The mapping from ssrfr's reason codes is data in `R/acquire-map.R`; ssrfr's `host-denied` and
`range-denied` are not admitted, since robotstxtr's policy states no deny rules. `body_truncated` is
`TRUE` only for a 2xx body over the ceiling, which ssrfr's `truncate_body` returns as its first
`max_bytes` bytes (`termination_reason = ceiling`, so `evidence_status = incomplete`; ROBO-ldpahknv); a
3xx, an unknown status or a status mismatch (libcurl and the status line
disagree) over it is `body_too_large`; a 4xx/5xx keeps its status outcome. A set `safety_block_reason` means
`evidence_status = safety_refused`, except an address-class code under `safety_level = crawler`, which
means `unreachable_local` (§3a; schema revision `2026-11-11.1`, ROBO-jqwukcog). `fetch_outcome` stays
`ssrf_blocked` at both levels.

**`evidence_status` (exhaustive):**

| `evidence_status` | Trigger | → decision path |
|---|---|---|
| `usable_body` | 2xx (excl. 206) within ceiling (`source_kind=fetched`), OR a supplied/local body (`source_kind ∈ {supplied, local}`) | fetched → §4 by `final_http_status`; supplied/local → `use_rules` `[application_choice]`, then §6; under `reader = "claude"` a body over 500,000 bytes, supplied, local or a 2xx other than 206, → `disallow_all` `[application_choice]` instead (§5i, §7) |
| `partial` | 206 | policy resolves per §4, but body unusable → `matcher_status = not_evaluated` (ADR-009 §2 row) |
| `incomplete` | body over ceiling or `termination_reason ∈ {deadline, ceiling}` | never a policy verdict, except a ruleset's §7 reading of a cut 2xx, and under `reader = "claude"` a 2xx cut that stored more than 500,000 bytes, or 500,000 at the ceiling, → `disallow_all` with `evidence_status` still `incomplete` (§7); otherwise `policy_status = not_evaluated` |
| `http_status` | final non-2xx status received (4xx/5xx) | §4 by `final_http_status` |
| `http_protocol_error` | 1xx received, or malformed redirect (`no_location`/`loop`/`empty_authority`) | §3 terminal-reason handling |
| `redirect_over_budget` | `terminal_redirect_reason = over_budget` | §3 engine exhaustion rule |
| `transport_fail` | DNS/connect/TLS/timeout/reset/chunk (`transport_error_kind` set), or a limit or check of our own (`error_class = "robots_client_limit"`); never with a `safety_block_reason` | §4 network, TLS and own-limit rows |
| `unreachable_local` | under `safety_level = crawler` only: an address-class refusal (`safety_block_reason` kept; no connection made; §3a) | §4 `unreachable_local` row (same cells as the network row) |
| `safety_refused` | refused for safety, reachability unknown. Under `safety_level = strict`: any ssrfr refusal incl. HTTPS→HTTP downgrade; under `crawler`: URL-shape refusals (`scheme`, `userinfo`, `port`, `parse`, `numeric-literal`, `malformed-address`), the transition codes `6to4`, `teredo`, `isatap` (ROBO-aoslfvnx) and `redirect-body` | never allow/deny; §3a (ADR 0001); sitemapr ADR-003 governs the guard |
| `not_applicable` | the row's URL or token was refused as input, so there is no evidence to read | `policy_status` / `matcher_status` = `not_evaluated`, `reason` `input_invalid`; `url_decision` absent |

`evidence_status` is the ADR-009 §2 versioned set; `source_kind` (a separate fact) distinguishes where
a `usable_body` came from. Supplied/local bodies (`allowed_by_robots_text()`, local-file inputs) are
NOT `not_applicable`: they carry a usable body, so the ruleset resolves to `use_rules` (a named
`application_choice` — there is no fetch status to interpret) and the matcher produces rule/default
decisions when a backend is available (§6). `not_applicable` is reserved for the genuinely-inapplicable
case.

Note (`http_protocol_error` for 1xx): a received 1xx is an HTTP/protocol outcome, deliberately kept
distinct from `transport_fail` (DNS/TLS/network). Current code lumps 1xx into `http_error`
(`R/fetch-policy.R:88`); this contract separates them (an implementation delta, §9).

<a id="redirect-handling"></a>

## 3. Redirect handling (per terminal reason, then per engine)

RFC 9309 §2.3.1.2 says crawlers SHOULD follow **at least five** consecutive redirects, incl. across
authorities, applying reached rules to the initial authority `[documented]`. Terminal reasons do NOT
share one engine column — each has its own provenance/action:

- **`downgrade` / SSRF / non-http(s) target** → decided by the `safety_level`, never by the ruleset
  (§3a). No engine documents refusing a downgrade; refusing one is a safety choice
  `[application_choice]`, made under `strict` only.
- **`over_budget`** (documented hop exhaustion) → engine rule:
  - `rfc9309`: `allow_all` `[application_choice]` (basis: RFC §2.3.1.2's documented `MAY`-treat-unavailable).
  - `google`: treat as 404, then apply the 4xx path `[documented]`.
  - `yandex`: hop cap `[documentation_gap]`; robotstxtr follows 5 `[application_choice]`; exhaustion →
    no verdict `[documentation_gap]`. YandexBot followed 4 on its one visit to the probe hosts (2026-12-13), and
    waiting for a second date stopped on 2026-12-25 (ROBO-ogwchglq).
  - `bing`: no documented cap; Bingbot follows 10 `[observed]`. The cell gives no verdict
    `[documentation_gap]`, because it also covers a fetch that stopped at 5, where Bingbot would go on. A chain
    of more than ten is read below.

  The hop budget is one L0 setting for every ruleset, `redirect_limit`, 5 by default: every engine
  that documents a robots.txt count documents five. Google's 10-hop figure is for general crawling
  (`design/engine-fetch-rules-sources.md`).

  A caller may set another limit (ADR 0001 §4, amended 2026-12-23). A chain that met more redirects
  than the engine follows has a policy category of its own, `redirect_past_engine_limit`, whatever it
  reached. For `google` past 5 `[documented]` and `yandex` past 5 `[application_choice]` the cell equals
  the `over_budget` rule above. For `bing` past 10 it is `allow_all` `[observed]`
  (`redirect_past_limit_allow_all`; owner decision, 2026-12-26, #125): Bingbot stopped after the tenth of
  twenty redirects and then fetched a page that the file behind them blocks, on 2026-12-15, 19, 21 and 23
  ([crawler-fetch-probes.md](crawler-fetch-probes.md), ROBO-ogwchglq). `rfc9309` and
  `assumed_rfc9309` have no maximum and read the file reached `[application_choice]`: §2.3.1.2 only
  permits giving up. A chain that a limit under five cut short is `not_evaluated` with
  `policy_reason = redirect_limit_below_five` under every ruleset `[application_choice]`. The
  validator reports a file past five redirects as `redirect_past_engine_limit` (warning).
- **`no_location` / `loop`** (malformed redirect) → `evidence_status = http_protocol_error`. No engine
  documents a specific action → `[documentation_gap]`; a product may choose a deterministic result via
  an explicit `application_choice`, never labeled `documented`.
- **`empty_authority`** (a `Location` with an empty authority followed by a path, such as
  `https:///host/robots.txt` or `///host/robots.txt`; ROBO-mqsxyqkl) → `evidence_status =
  http_protocol_error`, not followed: nothing is requested from the host WHATWG reads from the path
  (RFC 9110 §4.2.1: an http URI with an empty host is invalid). Its own policy category,
  `redirect_empty_authority`:
  - `google`: `allow_all` `[observed]`: Googlebot did not follow one and crawled the host as if it
    had no robots.txt (`design/sitemap-url-crawler-readings.md`, probe of 2026-12-11).
  - `bing`: `[documentation_gap]`: bingbot did not follow one either (five dates, 2026-12-13 to
    2026-12-24) and fetched the homepage within seconds each time, so it does not read the host as
    closed. It never asked for the page the unread file blocks, so the cell gets no verdict.
  - `yandex`, `rfc9309`, `assumed_rfc9309`: `[documentation_gap]`.

  The stop runs in `acquire_robots()` before ssrfr's checks of the target, and what follows the
  slashes is never read as a host: `https:///169.254.169.254/x`, `https:///127.0.0.1/x`,
  `https:///[::1]/x`, `https:///%2F/x`, `https:///\xff/x` and `https:///:80/x` report
  `empty_authority` with no `safety_block_reason`, not ssrfr's `cloud-metadata`, `loopback` or
  `parse` refusal, and nothing is fetched. A Location the stop does not match, a bare `https://`,
  `https:///` or `//` or one whose slashes are followed by `?` or `#`, names no host: ssrfr refuses
  it as `parse` (`safety_refused`).

Within budget: `rfc9309` follows cross-authority, reached rules → initial authority `[documented]`;
`google` follows at least five (cross-authority not separately restated → `[inferred]`); `yandex`
follows incl. cross-host, target's directives apply and the target must return 200 `[documented]`;
`bing` `[documentation_gap]`. None of the engines conditions a redirect on its scheme: an HTTPS→HTTP
hop is followed `[inferred]` for `rfc9309`, `google` and `yandex`, and is `[documentation_gap]` for
`bing`.
The validator's redirect codes (ROBO-gokbvzcb) decide "same site" by the registrable domain from
the Public Suffix List (`rurl::get_domain()`), comparing an IP literal or a host with none whole;
this is reporting only and changes no fetch.
A followed HTTPS→HTTP hop, anywhere in the chain, is reported as `redirect_downgrade_followed`
(info; ROBO-cscdbael): only `crawler` follows one, and on the reading above no engine refuses it.

### 3a. Safety level (ADR 0001)

`safety_level` is independent of `robots_policy_ruleset`. It decides what the fetch may do; the ruleset
decides what an outcome means.

| `safety_level` | HTTPS→HTTP redirect | address-class refusal | transition or URL-shape refusal |
|---|---|---|---|
| `strict` (default) | refused → `safety_refused` / `https_downgrade` | `safety_refused` | `safety_refused` |
| `crawler` | followed as an ordinary hop | not dialed → `unreachable_local`, `safety_block_reason` kept | `safety_refused` |

Address-class codes: `loopback`, `private`, `link-local`, `cloud-metadata`, `shared`, `unspecified`,
`this-network`, `multicast`, `reserved`, `ipv4-mapped`, `ipv4-translated`, `ipv4-compatible`, `nat64`.
Transition codes: `6to4`, `teredo`, `isatap`. URL-shape codes: `scheme`, `userinfo`, `port`, `parse`,
`numeric-literal`, `malformed-address`. `fetch_allow_ranges` reopens the listed ranges at either level
(it cannot reopen 6to4 or Teredo).

A transition-code refusal says nothing about whether the target is internal. ssrfr refuses every 6to4
(2002::/16) and Teredo (2001::/32) address whatever IPv4 it wraps, because its reachability is unknown,
and refuses ISATAP around a private IPv4 even under a global prefix (`2600::5efe:a00:1`), which a site's
ISATAP router routes publicly (RFC 5214). The code alone cannot tell such a target from an internal one,
so `crawler` records each as `safety_refused`, not `unreachable_local`, even when the wrapped IPv4 is
loopback or the ISATAP prefix is link-local (robotstxtr does not unwrap the IPv4; ROBO-aoslfvnx).

`crawler` follows downgrades (ROBO-lwdxzdhw) and records an address-class refusal as `unreachable_local`
(ROBO-jqwukcog); the class of each ssrfr code is data in `R/acquire-map.R`. `fetch_allow_ranges` is recorded
on each fetched row as the caller passed it (ROBO-bamcjvwn).

<a id="status-policy"></a>

## 4. Status → policy (per `robots_policy_ruleset`, per-cell provenance)

Maps onto ADR-009 §2. Lifecycle-dependent cells resolve to `policy_status = context_required` (with the
documented possibilities), never a fabricated single verdict. `partial` (206) resolves policy but sets
`matcher_status = not_evaluated` (§2).

| Fetch outcome | `rfc9309` | `google` | `yandex` | `bing` |
|---|---|---|---|---|
| 200 | use_rules `[documented]` | use_rules `[documented]` | use_rules `[documented]` | `[documentation_gap]` |
| other 2xx (excl. 206) | `[documentation_gap]` (RFC maps "successful download", not every 2xx) | use_rules (processes 2xx body) `[documented]` | non-200 → allow_all (open) `[documented]` | `[documentation_gap]` |
| 206 / partial | `[documentation_gap]` | policy use_rules `[documented]`; body partial → `matcher not_evaluated` | non-200 → allow_all `[documented]` | `[documentation_gap]` |
| 4xx generic | `allow_all` `[application_choice]` (basis: RFC §2.3.1.3 documented `MAY`-access) | all 4xx **except 429** → allow_all `[documented]` | non-200 → allow_all `[documented]` | `[documentation_gap]` |
| 429 | `allow_all` `[application_choice]` (429 lies within RFC §2.3.1.3's 400–499 example range; this ruleset elects to treat it as unavailable) | read as a 5xx → `context_required` `[documented]` (since 2 December 2026, below) | non-200 → allow_all `[documented]` | `[documentation_gap]` |
| 5xx | MUST complete disallow, subject to cache/duration (§2.3.1.4/2.4) → `context_required` `[documented]` | stateful lifecycle (12 h no crawling / up to 30 days the last good copy, or no crawling without one / then by the site's availability) → `context_required` `[documented]` | non-200 → allow_all `[documented]` | `[documentation_gap]` |
| network / DNS / timeout | = unreachable → MUST disallow, subject to cache/duration → `context_required` `[documented]` | generally stops crawling until the issue is resolved, generally with no cached copy → `context_required` `[documented]` | `[documentation_gap]` (accessibility is a file requirement; retry/cache not enumerated) | `[documentation_gap]` |
| TLS failure (`tls_failure`) | = unreachable, as the network row → `context_required` `[documented]` | not named; read as a network failure → `context_required` `[inferred]` | `[documentation_gap]` (accessibility is a file requirement; retry/cache not enumerated) | `[documentation_gap]` |
| our own limit or check (`client_limit`) | nothing shows the file unreachable → `context_required` `[application_choice]` | Google may well read the file → `context_required` `[application_choice]` | `[documentation_gap]` (accessibility is a file requirement; retry/cache not enumerated) | `[documentation_gap]` |
| `unreachable_local` (`crawler` only; §3a) | = unreachable → MUST disallow, subject to cache/duration → `context_required` `[documented]` | = the network row → `context_required` `[documented]` | `[documentation_gap]` (accessibility is a file requirement; retry/cache not enumerated) | `[documentation_gap]` |

<a id="google-errors-2026-12"></a>

**Google's words for a robots.txt it can't fetch (#139).** Google rewrote this part of its page on
2 December 2026. Read from the page's raw HTML on 26 December 2026
(<https://developers.google.com/crawling/docs/robots-txt/robots-txt-spec>, "Handling of errors and
HTTP status codes"; the page says "Last updated 2026-12-04 UTC."; SHA-256 of the HTML
`064e3cde65518d70fa149a7e7c9ac8b8a87a560bfbb4f19fd3c69914afa0a5bc`; its text is under CC BY 4.0). The
rows, word for word:

> **4xx (client errors)** Google's crawlers treat all 4xx errors, except 429, as if a valid robots.txt
> file didn't exist. This means that Google assumes that there are no crawl restrictions.
>
> Don't use 401 and 403 status codes for limiting the crawl rate. The 4xx status codes, except 429,
> have no effect on crawl rate. Learn how to limit your crawl rate.
>
> **5xx (server errors) and 429 (too many requests)** If Google receives a 5xx or 429 status code when
> fetching a robots.txt file, Google follows this behavior:
>
> 1. For the first 12 hours, Google stops crawling the site but keeps trying to fetch the robots.txt
>    file.
> 2. If Google can't fetch a new version, for up to 30 days Google uses the last good version, while
>    still trying to fetch a new version. If there's no cached version available, Google stops crawling
>    the site.
> 3. If the errors persist for an extended period (about 30 days):
>    - If the site is generally available to Google, Google will behave as if there is no robots.txt file
>      (but still keep checking for a new version).
>    - If the site has general availability problems, Google will stop crawling the site, while still
>      periodically requesting a robots.txt file.
>
> **Other errors** If a robots.txt file can't be fetched due to DNS or networking issues (such as
> timeouts, reset connections, or interrupted connections), Google generally stops crawling the site
> until the issue is resolved. Unlike 5xx and 429 errors, Google's crawlers generally don't fall back to
> a cached copy of the robots.txt file.

Its change log (<https://developers.google.com/crawling/docs/changelog>, read the same day; SHA-256
`acd658c5c1e797951af932ab321cf18ce4a8e9d4bd664401845b9994c9726950`) says of the edit, under
December 2: "The update adds 429 alongside 5xx errors, corrects how uncached 5xx errors are handled,
removes the note about 503 retry frequency, generalizes the period of time where a robots.txt is
unreachable, and clarifies DNS and network error handling. Why: Google's crawler behavior hasn't
changed; we're correcting documentation inaccuracies so the page matches actual crawler behavior and
RFC 9309."

What the page said before is known here second-hand only (this file kept a paraphrase of the readings of
5 and 9 November 2026): 429 was named only as the exception to the 4xx row, a 5xx with no stored copy
meant no crawl restrictions, and a DNS or network failure was "treated as a server error".

How the cells follow from it:

- **429** is `context_required`, as a 5xx: what Google does depends on how long the errors last and on
  the copy it holds.
- **DNS, connect, timeout, reset and broken-off bodies** stay `context_required`, not `disallow_all`,
  though the page now names one outcome. That our fetch failed doesn't show that Google's does, and the
  page says "generally".
- **A TLS failure** isn't among the issues the page names, so its cell is `[inferred]`.
- **Our own limits and checks** (`error_class = "robots_client_limit"`, `R/acquire-map.R`) say nothing
  of what Google would have read: a header or a packed body over ssrfr's limits, a content coding it
  doesn't unpack (Google's crawlers take `deflate` and `br`), an R that can't unpack, and a connection
  that went to another address than the vetted one. `[application_choice]`, under `rfc9309` too.

**What was saved keeps the meaning it had.** The policy revision moved to `google-robots-policy-2026-12-26`.
A saved result of `robots_evaluate_url_v1()` keeps its cells and its `policy_ruleset_revision`, which says
under which reading of Google's page it was made; `google-robots-policy-2026-11-12` is the one from before
this change. A saved validation keeps the sentence of its day in `message`. `robots_fetch()` and
`robots_capture()` hold the status and the kind of failure, never what Google makes of them, so nothing in
them goes out of date. The one difference is `error_class`: a fetch of before this change that our own limit
ended reads `robots_network_error`, and only its `error_message` (`response-too-large`, `pin-mismatch`)
tells. Nothing in the package reads a saved result again under a newer revision.

**Non-robots advisory (`advisory`, never a verdict):** Yandex ignores `Retry-After` on 429 and
sustained 429 lowers host crawl-rate; Yandex recommends 503 to protect ordinary *pages* during
downtime. These are host/page crawl signals, not robots-file policy, and never enter `policy_action`.
(No Bing 429/5xx throttling claim is made — not established by a primary source.)

<a id="group-selection"></a>

## 5. User-agent group selection (matcher/ruleset capability, per engine)

Selected **before** path matching; a capability + ruleset revision, not a context axis (ADR-009 §1).
Since schema `2026-11-28.3` every v1 result row reports the mode its (reader or backend, token)
pair is assigned, with its evidence tier and the source below, in `group_selection`,
`group_selection_provenance` and `group_selection_source` (`design/reader-token-model.md`,
ROBO-bqfdoimn); a token on the google backend that Google's crawler table (§5a) does not list
under the google ruleset cites this section.
`[documented]` per engine:
- `rfc9309` — case-insensitive product-token match; merge all matching groups; `*` fallback only if
  none match. (RFC 9309 §2.2.1)
- `google` — most-specific matching user-agent; merge that agent's groups; do NOT combine specific
  with global. (Google robots.txt spec, "Order of precedence for user agents") A crawler may list
  two tokens, matched by either (`Googlebot-Image` also by `Googlebot`; common crawlers); the
  v1 `google` ruleset with the `google` backend follows that listing, and the `*` exemption of
  the AdsBot family, from a published token table; the legacy functions and the other rulesets
  read the caller's one token only (§5a, ROBO-fbbmvbob).
- <a id="group-selection-yandex"></a>`yandex` — the groups whose `User-agent` value is the longest
  ASCII case-insensitive prefix of `YandexBot/3.0`, at least `Yandex` long, else `*`
  (`prefix_else_wildcard`), `tester_observed` (Yandex robots.txt tester, 2026-11-30 and
  2026-12-04; robotstxtyandex 0.3.0, YDX-uawkbqtk; yandex-corpus `ydx-crawler-yandexbot-*`;
  ROBO-hegmdbon). So `YandexB`, `YandexBot/3` and `Yandex` groups bind YandexBot, a YandexBot group
  beats a Yandex group, and `YandexBot/4.0`, `Yandex/1.0` and `YandexBot 3.0` do not bind. The v1
  `yandex` backend, profile `yandex-0.4.0`, accepts `YandexBot` and its alias `Yandex` on that
  rule, and `YandexAdditionalBot`, which never falls back to `*` (`ranked_names_only`,
  `tester_observed`, 2026-12-14 and 2026-12-17; robotstxtyandex 0.5.0, #93): the groups named
  `YandexAdditionalBot/1.0`, else those named `YandexAdditional`, `YandexAdditional/`,
  `YandexAdditional/1.0`, `YandexAdditionalBot`, `YandexAdditionalBot/`, `YandexAdditionalBot/1`
  or `YandexAdditionalBot/1.`. The tester showed the names and two pairs; the ranks of other
  combinations are the library's policy. No other Yandex robot has a profile; any other token is assigned the core's
  generic mode (`project_behavior`, YDX-vmsxfcsc), which decides it since schema revision `2026-12-07.1`.
- <a id="group-selection-bing"></a>`bing` — `bingbot`'s own groups, else `*`, discarding others. A
  `User-agent` value of `bingbot` followed by `/`, a space or `*` (`bingbot/2.0`, `bingbot 2.0`,
  `bingbot*`) is a bingbot group (`exact_or_suffix_else_wildcard`), `tester_observed` (Bing
  Webmaster robots.txt tester, 2026-11-16 to 2026-11-26; robotstxtbing 0.2.0, rule B2; bing-corpus
  `bingbot-ua-suffix-served-v1` and `-submitted-v1`; ROBO-mtjcdmjm). `adidxbot` reads its own
  groups only (`exact_or_suffix_only`). For both, a dot or a digit after the name counts too,
  whatever follows (`bingbot2`, `adidxbot.x`; tester, 2026-12-12 and 2026-12-16; robotstxtbing
  0.5.0, #127), while `adidxbot/2.0` names no AdIdxBot group. Both are recorded profiles of the
  robotstxtbing 0.6.0 release manifest (`bingbot-2027-01-01.1`, `adidxbot-2027-01-01.1`; 45 and 38
  of 83 accepted tester cells, none of which covers the dot or the digit). `bingbot` and `adidxbot` also obey a fixed list of misspelled field names, so a
  `Useragent: bingbot` line opens a bingbot group, and a few lines with no colon, such as
  `Disallow /x`; no other token obeys any (Bing Webmaster Tools tester readings on two dates, not
  crawler logs; `design/robotstxtbing-v2-spec.md` section 9.2.4; ROBO-tteivedo, #86). Since 0.6.0 both
  also try an index Allow as its folder with a final `$` and read `Disallow /a:/b` as
  `Disallow: /b`. Only Bingbot reads `AllowAITraining` as `Allow` and can end a star group
  at a bare `User-agent:` after a rule with a value. [The integration contract](robotstxtbing-integration-v7-spec.md)
  gives the conditions. Bing's 2012 post ("To crawl or not to crawl") puts `msnbot` between `bingbot` and `*`;
  that tier is contradicted (robotstxtr backend-evidence-inventory row `nc-msnbot`) and is
  historical guidance at most, so `msnbot` is not a recorded profile and a `msnbot` group never binds
  bingbot. Any other token is assigned the core's generic mode (`project_behavior`, BING-qbleilcu),
  which decides it since schema revision `2026-12-07.1`.

What the crawlers themselves fetched from files with malformed lines agrees with the profiles above `[observed]`
(December 2026, read last on 2026-12-31,
[crawler-malformed-rule-probes.md](crawler-malformed-rule-probes.md#what-the-results-answer)). `Allow /x` with no colon
wins a tie with `Disallow: /x`, in either order, for Bingbot and Claude-User on two dates and GPTBot on one. A
`Useragent:` line opens a group for the same three (Bingbot on one date), and `User-agent x` with no colon for Googlebot
and Claude-User on two dates and GPTBot on one. Claude-User also obeys `Disallow /x` and the misspellings `Disalow`,
`Dissallow`, `Diasllow` and `DisallowAITraining`, as Google's matcher does. YandexBot, ClaudeBot and OAI-SearchBot left
no evidence.

Bingbot's skips, one date each (2026-12-31), differ from the `bing` profile, which allows all three paths: the
longer `Allow /s/t/` did not win over `Disallow: /s/` (c6a, #66), `User-agent Other` with no colon did not take the
`Disallow: /t/` after it away from `*` (c5b), and a `Disallow: /u/` after the line `User-agent: * Disallow: /t/` was
obeyed (c2b). The profile stays as it is until a second date (reading of 2027-01-07; maintainer, 2026-12-29).

Where the backends' group selection, parsing, matching or rule precedence make the same body
answer differently, the classes, fixtures, verdicts and sources are in
`design/engine-disagreements.md` (ROBO-glssaxva).

### 5a. Google crawler-token fallback (ROBO-mxsphtoo; pages read 2026-11-09)

Question: does a Google crawler token with no group of its own (`Googlebot-Image`) fall back to a
parent token's group (`Googlebot`) before `*`, and should the `google` matcher model it?

**What the vendored matcher does.** `src/matcher_binding.cpp` calls
`RobotsMatcher::OneAgentAllowedByRobots`, which wraps the token in a one-element vector and calls
`AllowedByRobots`. `HandleUserAgent` cuts each `User-agent` value in the file at its first character
outside `[a-zA-Z_-]` (`ExtractUserAgent`; `Googlebot/2.1` reads as `Googlebot`), compares that prefix
with the caller token as given (ASCII case-insensitive), and sets `ever_seen_specific_agent_` on an
equal pair. `disallow()` reads the `*` rules only when no such group was seen. So `Googlebot-Image`
obeys a `Googlebot-Image` group, else `*`, never `Googlebot`, and `Googlebot` never reads a
`Googlebot-Image` group `[application_choice]` (the binding; the `Googlebot-Image` half is pinned by
`tests/testthat/test-crawler-tokens.R`; the other by `tests/testthat/test-edge-decisions.R`, "Google cuts a
User-agent value to its token, RFC 9309 drops it", on the v1 path only). The roxygen of `allowed_by_robots_text()` already
says a crawler obeys the groups whose token equals its own, else `*`; what it lacks is the sentence
that a token never reaches a parent token's group.

The multi-agent `AllowedByRobots(body, &user_agents, url)` is not an ordered fallback: every listed
token's groups count as one specific group, their rules compete by longest match, and `*` is dropped
if any token was named (`robots.h`: "allowed to be fetched by any member"). Passing
`{Googlebot-Image, Googlebot}` merges the two groups instead of preferring the first. The vendored
matcher also ships `RobotsMatcher::disallow_ignore_global()` (`src/robots.cc`), which decides from the
specific groups only and never reads `*`: the upstream hook for the `*`-ignoring crawlers below.
Until ROBO-fbbmvbob the binding called neither it nor `ever_seen_specific_agent()`; the
crawler-token layer of the v1 `google` ruleset now calls both (Decision, below). The legacy
functions' single-token calls are unchanged, and this paragraph describes them.

**What Google documents.** The common-crawlers page gives each crawler a "User-agent token in
robots.txt" cell and says: "Some crawlers have more than one user agent token; you need to match only
one crawler token for a rule to apply."

| Crawler | Tokens listed | Tag | Source |
|---|---|---|---|
| Googlebot | `Googlebot` | `[documented]` | common crawlers |
| Googlebot Image | `Googlebot-Image`, `Googlebot` | `[documented]` | common crawlers |
| Googlebot Video | `Googlebot-Video`, `Googlebot` | `[documented]` | common crawlers |
| Googlebot News | `Googlebot-News`, `Googlebot` | `[documented]` | common crawlers |
| Google-InspectionTool | `Google-InspectionTool`, `Googlebot` | `[documented]` | common crawlers |
| Google-CloudVertexBot | `Google-CloudVertexBot`, `Googlebot` | `[documented]` | common crawlers |
| GoogleOther | `GoogleOther` | `[documented]` | common crawlers |
| GoogleOther-Image | `GoogleOther-Image`, `GoogleOther` | `[documented]` | common crawlers |
| GoogleOther-Video | `GoogleOther-Video`, `GoogleOther` | `[documented]` | common crawlers |
| Google StoreBot | `Storebot-Google`; since 4 December 2026 "may ignore robots.txt rules (including the global `*` user agent) when crawling merchant sites under Google Merchant Center agreements" | `[documented]` | common crawlers, then special-case crawlers |
| Google-Extended | `Google-Extended` | `[documented]` | common crawlers |
| Google Favicon (retired) | `Googlebot-Image`, `Googlebot` | `[documented]` (historical) | special-case crawlers |
| AdsBot-Google-Mobile-Apps (retired) | `AdsBot-Google-Mobile-Apps`; "obeyed AdsBot-Google robots rules, but ignored the global user agent (`*`)" | `[documented]` (historical) | special-case crawlers |
| AdsBot-Google, AdsBot-Google-Mobile, Mediapartners-Google | own token; "The global user agent (`*`) is ignored." | `[documented]` | special-case crawlers |
| APIs-Google | none: "Because APIs-Google delivers user-configured webhook notifications, it ignores robots.txt rules." | `[documented]` | its own page and, since 23 November 2026, user-triggered fetchers |
| user-triggered fetchers | no robots token; they "generally ignore robots.txt rules". One that the page does not list, Gemini's `GoogleAgent-URLContext`, obeys a `Google-Extended` group, else `*`, and not a group naming itself (§5j) | `[documented]`; Gemini's binding `[inferred]`, from its cases `[observed]` 2026-11-20 and 2026-12-08 to 2026-12-10 | user-triggered fetchers; agent-view-research rendering/google.md |

So current guidance means a `Googlebot` group applies to Googlebot Image, Video and News,
Google-InspectionTool and Google-CloudVertexBot, and a `GoogleOther` group to GoogleOther-Image and
GoogleOther-Video `[documented]`. A crawler with a single token and no group of its own follows `*`:
the spec's precedence example says "Storebot-Google follows group 2, because there is no specific
Storebot-Google group", and, for the "Otherbot (web)" row, "Other Google crawlers follow group 2"
(group 2 being `*`) `[documented]`.

What the pages leave open:
- **Which group wins when both tokens have one** (a `Googlebot-Image` group and a `Googlebot` group).
  The spec says "Only one group is valid for a particular crawler", chosen as "the group with the most
  specific user agent that matches the crawler's user agent", and its example has `googlebot-news`
  follow its own group over a `googlebot` group "because group 1 is the most specific group". That is
  one crawler, in an example; no page states the rule for the two-token crawlers in general
  `[documentation_gap]`.
- **Whether the parent group applies at all once the child has a group of its own**; the "only one
  group is valid" sentence implies not, but no page says so for the token pairs `[documentation_gap]`.
- **The spec's "Otherbot (news)" row**: "Other Google crawlers that crawl news content, but don't
  identify as googlebot-news follow group 2. Even if there is an entry for a related crawler, it is
  only valid if it's specifically matching." Read broadly, an entry for a related crawler (`googlebot`,
  group 3 of that example) does not reach a crawler of another name, which is what the
  common-crawlers listing does for the two-token crawlers. The two agree only if "specifically
  matching" means "matching one of the crawler's listed tokens", which neither page says
  `[documentation_conflict]`.

**Divergence (before ROBO-fbbmvbob; still the legacy functions').** robotstxtr's single-agent
binding diverges from the common-crawlers token listing for the seven two-token crawlers: a caller
asking for `Googlebot-Image` on a body with a `Googlebot` group and a `*` group gets the `*` rules,
where Google's listing applies the `Googlebot` group. It agrees for the single-token crawlers. The
`*`-ignoring special-case crawlers are a second divergence: given a token with no group, the binding
falls back to `*`. §6's `token_policy = arbitrary_valid` (Google's matching for the token) covered
both in letter, but a caller naming a Google crawler token will reasonably read the result as that
crawler's.

**Options considered.** (1) a documented token map, as an opt-in; (2) leave it to the caller, who
cannot see from R whether a specific group was seen (`decision_source = default_allow` covers both
"own group, no rule matched" and "no group, no `*` rule matched"); (3) document only. Feeding the map
to the multi-agent `AllowedByRobots` is cheaper but wrong: it merges the two groups by longest match,
against "Only one group is valid".

**Decision (ROBO-fbbmvbob, settled 2026-11-11).** Option 1, as the default of the v1 `google`
ruleset with the `google` backend, not an opt-in, with a NEWS bullet: the tool answers "would this
crawler be allowed", and Google documents this as its crawlers' behavior.

- The token map is data, `google_crawler_tokens_v1()`, published as
  `robots_engine_contract_v1()$matcher_capability$google$crawler_tokens` (`engine-contract-v1.md`,
  "Google crawler tokens"): the seven two-token crawlers above with their parent tokens
  (`exact_else_parent_else_wildcard`), and AdsBot-Google, AdsBot-Google-Mobile and
  Mediapartners-Google (`exact_only`). The retired Favicon and AdsBot-Google-Mobile-Apps rows are left
  out. APIs-Google was `exact_only` too until #144 (2026-12-26). Google moved it from the special-case
  crawlers to the user-triggered fetchers on 23 November 2026, because its requests "ignore robots.txt
  rules", so no group binds it. Its row is now the plain matcher's reading of the token,
  `[application_choice]`, with a note that says so. So are the rows of every other crawler whose
  operator says that it ignores robots.txt, such as FeedFetcher-Google, Google-Safety and Slackbot
  (`crawler_token_statements()`, with the operators' words in `design/crawler-token-list.md`), and of
  the two whose operator says that another crawler's group binds them, Applebot and
  AdsBot-Google-Mobile-Apps. Storebot-Google keeps its `[documented]` row, with a note.
  The caller's token is compared whole and ASCII case-insensitively.
- A two-token crawler queries its own token first; when no group names it specifically
  (`ever_seen_specific_agent()`, read in the binding, never inferred from a decision), it queries
  the parent token; else `*`. The groups are never merged: own group wins, as in the spec's
  `googlebot-news` example; beyond that example the precedence is `[inferred]`, and the
  "Otherbot (news)" conflict stays open.
- The AdsBot family decides through `disallow_ignore_global()`; with no group of its own it is
  allowed, with no line (the `matching_line()` of the matcher reports the `*` line there).
- The result records which token's group decided (`group_token`: the token, the parent token, `*`
  or `NA`).
- Scope: the legacy functions and the other rulesets keep the single-token answer, and
  `allowed_by_robots_text()` says so; `as_legacy_robots_decisions_v1()` converts `google`/`google`
  rows, so it carries the layer's answer. The google policy
  revision moves to `google-robots-policy-2026-11-12` and the schema revision to `2026-11-12.1`.

Caveat: this makes `google` a crawler-aware layer above the matcher, read from Google's crawler
documentation. The map must be re-checked against the pages in §10 when they change. No crawler has
confirmed it: on two lab hosts made for the question Googlebot read robots.txt from 2026-11-12 to
2026-12-24, but `Googlebot-Image` never came
([target-encoding-matrix.md](target-encoding-matrix.md#crawler-readings-through-2026-12-24)).

### 5b. Google fidelity audit (ROBO-deehqhlc)

**Method.** The reference is the pristine upstream google/robotstxt at
`22b355ff855419e6a3ff8ff09c0ad7fdb17116f9`, the SHA the vendored matcher pins: a command-line driver
(`dev/google-fidelity/reference.cc`) calls `RobotsMatcher::OneAgentAllowedByRobots()` on the raw body
bytes and reports the decision and `matching_line()`. Anyone can build it from a clean checkout
(ROBO-basbqqdh): provision a google/robotstxt source directory at that SHA yourself (nothing is
downloaded, `design/PRD.md` slice C5), make Abseil visible to `pkg-config absl_strings` (through
`PKG_CONFIG_PATH`, or by setting `ABSL_PREFIX` to its install prefix), and run
`ROBOTSTXTR_GOOGLE_UPSTREAM=<dir> sh dev/google-fidelity/build-reference.sh`. The script refuses a
`robots.cc` or `robots.h` whose SHA-256 differs from the values it carries, compiles the checked copies
with the driver, and writes `tmp/google-fidelity/google-ref` (gitignored; `-o <dir>` elsewhere). Then
`Rscript dev/google-fidelity/differential.R tmp/google-fidelity/google-ref` replays the fixtures and
exits 0 when nothing drifted. It exits 1 when the live answers drift from the answers `cases.R` records,
or on an unexpected row (a difference the `gf_expected` table does not list), a mismatched row (one
that differs, but not as the table says) or a stale row (one the table lists that agrees). The same body, token and URL go to each robotstxtr Google path:
`robots_evaluate_text_v1()` with the `google` backend under every ruleset (`google`, `rfc9309`,
`assumed_rfc9309`, `bing`, `yandex`: each reads a supplied body as `use_rules` at any size, so every
row that passes input screening reaches the matcher and equals the `google` row, save the
crawler-token layer of the `google` ruleset (class 6), so the window bodies run
under `google` only); `allowed_by_robots_text()`; and `allowed_by_robots_url()` and `robots_evaluate_url_v1()`
(`google`/`google`), which take no body argument, so the body is served at the ssrfr boundary
(`tests/testthat/helper-fake-ssrfr.R`), with no network. The decision and the matched line are
compared. The inputs are synthesized: empty-value rules; the window (a rule after byte 512,000, a
line across it, a line whose line feed is byte 512,000 or 512,001, a rule past the 524,288-byte fetch cut);
URL targets (query, fragment, empty path, bare origin, port, `%2F`, escapes in both cases, raw and
escaped non-ASCII, `;` parameters); `*` and `$`; tokens (case, `Googlebot-Image` and `Googlebot-News`
beside a `Googlebot` group, a caller token with a version, an unknown token, file tokens with a
version, repeated, shared and split groups, a rule before any group); CRLF, lone CR, mixed endings,
a BOM; invalid UTF-8 in a rule and in a `User-agent` value; lines past the upstream 16,663-byte line
buffer; the typos upstream accepts; empty, scheme-less and `ftp:` URLs and an empty token; a NUL byte
before a key and inside a rule value; and the `index` family, the boundaries of `HandleAllow`'s
`index.htm` fallback (suffixes, case, query slashes, the retried `$` pattern's priority, Allow-only
asymmetry; ROBO-yuqtnqbj, `design/library-comparison.md` class 22), where every path agrees; and
the families promoted from the 2026-11-18 source audit (ROBO-vxmeoqcr; findings record
`design/google-source-audit.md`): `colon` (the first colon splits the line, so
`Disallow /ignored:/target` blocks `/target`), `whitespace` (VT and tab in the missing-colon
recovery), `truncation` (one line cut at 16,663 bytes in each of its states), `userinfo` (`u;v@`
against `u%3Bv@`, on the two legacy paths only: the v1 paths leave userinfo out, ADR 0002) and
`priority` (trailing and redundant `*` count in a pattern's length).
Fixtures and recorded reference answers: `dev/google-fidelity/fixtures/cases.R`; the differential,
which re-derives the answers from the binary: `dev/google-fidelity/differential.R`. No package test
reads the cases since the test cutover (4c723b1). `tests/testthat/test-spec-compliance.R` holds cases
of its own for classes 1, 2, 3, 5 and 6 below and for the `priority` family; no test holds the
`colon`, `whitespace`, `truncation` or `userinfo` family.

Every path agrees with the reference on decision and line, outside these classes:

| # | Class | Fixture | Reference | robotstxtr | Verdict |
|---|---|---|---|---|---|
| 1 | an `Allow`/`Disallow` with an empty value (also `Disallow: # comment`) matches at priority 0 | `User-agent: FooBot` / `Disallow:`, URL `/x`; also a colon whose value the 16,663-byte line buffer cuts away (`truncation`) | allowed, line 2 | allowed, `default_allow`, no line, type `none` (all paths) | DELIBERATE: PRD §6.6 match-metadata rules ("an empty path is ignored", restated as `default_allow`), `normalize_ignored_empty_path()` for the legacy paths; `match_google_v1()` copied it into v1 in `af141e7`. Documented for v1 in `design/engine-contract-v1.md` (ROBO-dhwinnii). The Yandex backend reports an empty `Disallow` as `effective_empty_disallow` with its line, and an empty `Allow` as `default_allow` with no line, as here |
| 2 | the 512,000-byte window (v1 paths) | a rule starting at byte 520,001; `Disallow: /private-drafts/` across byte 512,000 | disallowed, line 3 (no window) | allowed, `default_allow` | DELIBERATE: §7, the window `[documented]`, the cut line dropped `[application_choice]` (ROBO-phfbpfiy) |
| 3 | the `max_bytes` cut (`allowed_by_robots_url()`) | a rule starting at byte 520,001 or 530,001; `Disallow: /private-drafts/` across byte 512,000; `Disallow: /private` ending at byte 512,000, its line feed byte 512,001 | disallowed, line 3 | allowed, `default_allow`, `body_truncated` | DELIBERATE: `allowed_by_robots_url()` `max_bytes` (512,000 by default, Google's window, ROBO-uwveumyp; complete lines, ROBO-ldpahknv); §7; §9 delta (c). The v1 paths read the last fixture (class 2 agrees there): accepted, §7 |
| 4 | input screening | URL `""`, token `""`; on the URL paths also `example.com/private`, `ftp://example.com/private`; on the v1 paths also a caller token that is not an RFC 9309 `identifier` (`Googlebot/2.1`, `Googlebot Image`) | a decision (`""` is path `/`; `""` as agent reads `*`; a token that is not an identifier names no group, so it reads `*`) | no decision, `input_unknown` / `input_invalid` | DELIBERATE: PRD §6.6 input rules; the roxygen of `allowed_by_robots_text()` and `allowed_by_robots_url()` (HTTP(S) only). The identifier screen is the v1 facades' on the `google` and `rfc9309` backends, under every ruleset (RFC 9309 §2.2.1; ROBO-mtmkpwuf, `engine-contract-v1.md` "Accepted matcher-profile selectors"); the legacy paths read such a token as given and agree with the reference |
| 5 | a NUL byte in a fetched body: upstream parses each line as a NUL-terminated C string, so the line ends at its first NUL | `User-agent: *` / `\0Disallow: /x`, URL `/x`; `User-agent: *` / `Disallow: /a\0b`, URLs `/a`, `/ab` and `/ac` | `/x` allowed, no line (an empty line); `/a`, `/ab`, `/ac` disallowed, line 2 (the rule `/a`) | the same: the Google backend cuts each line at its first NUL (`R/body-decode.R`). Until ROBO-pvqrfvol it removed every NUL and read on (ROBO-hcqrzikz): `/x` disallowed, `/a` and `/ac` allowed | RESOLVED (ROBO-pvqrfvol): upstream parity; the cases stay in the fixtures as agreeing cases, out of `gf_expected`. What Googlebot does in production is unverified |
| 6 | the crawler-token layer (`v1_text:google` and `v1_url:google` rows only) | the `agent` body (`Googlebot` group, `*` group, `googlebot-news` group), token `Googlebot-Image`, URLs `/g` and `/star` | `/g` allowed, no line; `/star` disallowed, line 5 (the one token reaches only `*`) | `/g` disallowed, line 2, `rule_disallow`; `/star` allowed, `default_allow`, no line (the `Googlebot` group) | DELIBERATE: §5a Decision (ROBO-fbbmvbob), Google's common-crawlers token listing. The legacy paths and the other rulesets' v1 rows agree with the reference |

Classes 2 and 3 split the entry points. `allowed_by_robots_text()` has no window, so it agrees with
the reference on any over-window body. `allowed_by_robots_url()` reads a fetched body up to its
`max_bytes` cut, 512,000 bytes by default (ROBO-uwveumyp), so at the default it reads what the v1
paths read, save a line whose line feed is byte 512,001 (§7); with a larger explicit `max_bytes`,
such as `524288`, it agrees with the reference on a rule between bytes 512,000 and the cut, which the
v1 paths do not read, and not on a rule past the cut (class 3). The v1 paths follow Google's
documented 512,000-byte limit.

A private corpus run of the `google`/`google` v1 path against the same reference found class 1 and
no decision difference.

### 5c. The aipref AI-training policy token (ROBO-kzyfejcv; validator only)

draft-kelley-aipref-training-preference-signal-00 is an individual Internet-Draft (dated 2026-10-30,
expires 2027-05-03; no formal IETF standing), so everything below may change with its next revision
(https://datatracker.ietf.org/doc/draft-kelley-aipref-training-preference-signal/). It states an
AI-training preference with an ordinary group keyed by the policy token `__usage_ai-training`, and
"introduces no new directive names and no new grammar", leaving RFC 9309's path language,
precedence and group structure unchanged (abstract, §1): a disallowed path is a preference against
training on it, an allowed path one in favor, and no such group means no preference. Two rules
differ from crawler group selection: a `User-agent: *` group must not be read as matching the
token, and the token matches exactly, apart from case (§4.1, §4.2). A group may name several
policy tokens, and policy tokens and other product tokens may be mixed in a group (§4.1). The
token says nothing about crawling (§4.4). Which crawler operators read it, and from when, is the
dated vendor record in §7a; this section repeats none of it.

No matcher or decision changes here. A token group stacked onto `*` gives its rules to every
crawler on the `google_yandex`, `google_bingbot` and `bing` rows of
`design/engine-disagreements.md` class 1b when only blank lines come between; the `yandex` row
ends the run at the first blank line (Y5, ROBO-akmpmvht). With a directive between
(`Crawl-delay`, `Sitemap` or an unknown field such as `Content-Signal`, class 1), the
`google_yandex` and `google_bingbot` rows still stack and the `bing` and `yandex` rows end the
run there. The validator (`robots_validate_text()`,
`robots_validate_url()`) reads the draft as follows:

| Code | Severity | When |
|---|---|---|
| `ai_training_preference` | info | A User-agent value is the token whole, ASCII case aside. One per group, on its first such line; the message lists the group's own rules (an empty Disallow as no restriction), and never merges in `*` or names another group. |
| `ai_training_token_near_miss` | warning | The value's leading `[A-Za-z_-]` run, with `_` and `-` removed and ASCII-lowercased, is `usageaitraining`, but the value is not the token (`__usage_ai_training`, `usage_ai-training`, `__usage-ai-training`, `__usage_ai-training/1.0`). For a suffix the message adds that Google's matcher still reads the token. |
| `ai_training_group_extra_line` | warning | A directive other than Allow, Disallow and User-agent, and not file-level (Sitemap, Host, Clean-param), in a group that names only the token, such as `Crawl-delay`: before the group's last rule, or anywhere when the group is the file's last. |
| `ai_training_token_stacked` | warning | A policy-token User-agent line (a `__usage_` key, the token or a near miss) shares a group with `*`, or with a crawler or another policy token and a directive line sits between them. The message says Bing joins the lines only when nothing but blank or comment lines comes between, which a `*` line alone can satisfy, and names the Bing crawlers that read a misspelled `User-agent` line Yandex does not. |

Blank and comment lines are RFC 9309 emptylines, and the draft allows mixed groups, so
consecutive or comment-headed User-agent lines naming crawlers and the token stay silent. The
token and its near misses are one class, so a repeat of the token across a directive is not
stacking. A line after the last rule of a token group that another group follows may head that
group (a `Content-Signal` line just before `User-agent: *`), so `ai_training_group_extra_line`
leaves it out; a `Crawl-delay` there is missed too. In the file's last group nothing follows, so
such a line is reported. A User-agent line naming no crawler (empty, or led by a byte outside
`[A-Za-z_-]`) is never named by `ai_training_token_stacked` and does not make a token group mixed,
and neither does a value Google reads as the token (`__usage_ai-training/1.0`). On a body cut at
`max_bytes`, the last group read is not taken as the file's last. A near miss in a group that also
names the token says the token's line carries the preference. Every agent name in these messages is
elided past 64 characters (its first 60 and `...`), so message size stays linear in the rows.

The token is never reported as `wildcard_rules_not_inherited`, and neither is a value Google's
matcher reads as the token. On a body holding a NUL byte all four codes follow Google's reading,
like the other group checks, and their messages say so (Google ends the line at the NUL, and the
package's Bing and Yandex matchers read past it; ROBO-xuusttbp, ROBO-bejtpxhh). No recorded source
says how Bing or Yandex read a NUL. They are kept for a body cut at `max_bytes`, where the info says lines past the cut
were not read; a User-agent line past the cut could still join the last group. A
`DisallowAITraining:`-style key is a different mistake, read by Google as `Disallow` for the whole
group: `accepted_directive_prefix_live` reports it where Google applies it,
`accepted_directive_prefix_canceled` where only an identical Allow stops it,
`accepted_directive_prefix_redundant` where another line gives the same rule, and
`accepted_directive_prefix` otherwise (ROBO-xglcoagv, ROBO-xdzgtkmm); each message points to the
policy token group. The canceled and redundant messages advise deleting the line, except in a file
with a line only Bing's own crawlers read (`Disallow-extra:`, `Disallow /x` and the like). What
Bing does there without the line depends on the lines around it, so they give no advice: they say
whether Bingbot or AdIdxBot obeys the line and gets the same rule from no other line, or follows no
identical Allow, and ask to check what the two do first (ROBO-tteivedo). They give none either where
following it would join or part groups for the package's Bing, Yandex or RFC 9309 matcher
(ROBO-krwiccrm). Out of scope until the draft stabilizes: a public API answering "is training
on this path opted out?". Pinned by `tests/testthat/test-ai-and-license-signals.R`.

### 5d. User-agent lines joined across a non-rule line (ROBO-xepnhfgs; validator only)

Google's parser starts a new group only after an `Allow` or `Disallow` line (`src/robots.cc`,
`RobotsMatcher::HandleUserAgent`: only `HandleAllow` and `HandleDisallow` set `seen_separator_`),
so a `User-agent` line after a `Sitemap`, `Crawl-delay` or blank line joins the open group, and
that group's rules reach the agents before it. Publishers read those lines as neutral: in
news-ai-access's stored files (NEWS-caacyart), most of the sites where a strict reader and Google
disagree have this shape, such as `User-agent: *` / `Sitemap: …` / blank /
`User-agent: bingbot` / `Disallow: /news/`. Bing ends the run at a `Sitemap`, `Crawl-delay` or
unknown field with a colon, and joins across blank and comment lines; the package's Bing matcher
reads any other ASCII name as such a field, a `User-agent` typo among them, but for the
names its own crawlers obey (`User agent`, `Useragent` and `User-agents`, for Bingbot and AdIdxBot;
ROBO-tteivedo, #86) (`design/engine-disagreements.md` class 1;
`design/robotstxtbing-v2-spec.md` sections 9.2.4 and 9.3, rule 2a). A line with no colon ends the run
too when more words follow `Crawl-delay` or a word that names no field Bing knows, and is read
through when such a word stands alone (rule 2a as robotstxtbing 0.5.0 has it, #76; until then any
line led by an unknown word ended it, and `Crawl-delay 5` did not). Since 0.4.0 a colon-less `Disallow /x` or `Allow /x` that Bingbot and AdIdxBot obey ends it
for those two, as a rule does (#86). A line it reads as malformed, with an empty name, a name outside ASCII or no colon after
a known field name (section 9.2; a byte-order mark leading line 1 among them, since Bing never
strips one), is untested in that place, and the package's bing backend reads through it
(ROBO-ndiuemji, ROBO-gkwhuxhz). Yandex Webmaster's
robots.txt analysis ends it at a blank, comment or `Crawl-delay` line: question Y5
(`design/engine-disagreements.md`) allowed `/y5/cd/x`, `/y5/comment/x` and `/y5/blank/x`, observed
2026-11-13 and recorded in the ROBO-bpywsjwv tester comments, and finalized on two dates since.
The package's Yandex backend does the same (ROBO-akmpmvht, ROBO-jtsmzesl). Yandex ends the run at `Sitemap`,
`Host`, `Clean-param` and unknown fields too (robotstxtyandex `ydx-sgb-*`, 2026-07-23; all but `Host` again on
2026-12-27 and 2026-12-30), so the
messages name Yandex there (ROBO-qezwufjc). A line with no colon does not end it: the tester skipped
`Foobar`, `Foobar baz`, `Crawl-delay 5`, `Disallow /own` and `Disalow /own` on two dates, 2026-12-27
and 2026-12-30, and so does robotstxtyandex 0.6.0 (#203). A line that starts with a colon, or whose
only colon is in a comment, is untested there, and the messages say so.

| Code | Severity | When |
|---|---|---|
| `user_agent_joined_across_directive` | warning | A `User-agent` line of a group follows a directive (`Sitemap`, `Crawl-delay`, `Host`, `Clean-param`, `Content-Signal`, any unknown field) that sits after the group's previous `User-agent` line. The message names the line the group opened on, the directive lines (three at most), the group's rule lines (a range and count past five), the agents that gain them (five at most), a full block (`Disallow: /` with no non-empty `Allow`), where Bing ends the group (for Bingbot and AdIdxBot by the misspelled field names and colon-less lines each obeys, and a `*` group names Bingbot apart where its reading differs, ROBO-tteivedo; at the first directive with a colon and an ASCII name, or at a line with no colon where more words follow `Crawl-delay` or a word that names no field it knows, rule 2a; one it reads as malformed coming first, such as a colon-less `Sitemap x` or a name outside ASCII, is named as untested on Bing. Bing's tester ended a stacked run at `Disallow /x` and at `Crawl-delay 5`, and read through `Foobar`, on two capture dates, 2026-12-12 and 2026-12-16 (robotstxt-cpp-bing `stack-names-v1`); since robotstxtbing 0.5.0 the package's Bing matcher does the same with the last two. A colon-less `Disallow` it reads through stays untested, and the message names the similar captured line. A colon-less `Disallow /x` is a rule to Google, so no such warning reaches it, ROBO-twkgigtz), and where Yandex does: at the first blank or comment line, or line with a colon that is not `User-agent` to it, between; it skips a line with no colon, and when a line that starts with a colon, or whose only colon is in a comment, comes first, by the next such line if there is one, naming that line's reading on Yandex as untested. For agents not meant to get the rules, the fix ends their group with an empty `Disallow:` (or deletes a lone earlier `User-agent` line that only holds a file-level line); for agents meant to share them, it moves a file-level line (`Sitemap`, `Host`, `Clean-param`) out of the run, so Bing joins too. Moving a line out never helps the first case: it makes the `User-agent` lines adjacent, and every engine then joins them. Where Bing or Yandex would give an earlier agent the rules but does not read every rule line as a rule, such as `Disalow /own`, the message says only that not every crawler reads all of these rules as Google does (#239). |
| `user_agent_joined_across_blank` | info | Only blank or comment lines sit between the two `User-agent` lines. Google and Bing read one group; Yandex ends it at the first such line. It skips a line with only a form feed or vertical tab, so where nothing else lies between, the message says that all three read one group, and a line that is untested on Yandex is named as that (#242). Where Bing or Yandex does not read every rule line as a rule, the message says so and gives no advice (#239). The message names only the agents since the group's last directive break, whose warning names the agents before it and says where Bing ends the group, or that its reading there is untested. Not reported when a directive follows later in the run, before the group's first rule: that line's warning names these agents. |

Each code is anchored on the later `User-agent` line, one report per break. Consecutive
`User-agent` lines, the deliberate way to share rules, stay silent, and so do a line naming no
crawler, a line whose only earlier agents share its name (a repeated
`User-agent: *` / `Crawl-delay: 10`) and a group with no rule or only empty ones. A policy-token line is left to
`ai_training_token_stacked` (§5c), so one line gets one report, and a policy token is never named as
an agent that gains rules. `wildcard_rules_not_inherited` is unchanged and still anchors on the
group's first `User-agent` line, which on a joined group is the earlier agent's line (line 7 in the
Sitemap example's test, the second `*`), not the named crawler's. On a body holding a NUL byte the codes
follow Google's reading and say so. Pinned by `tests/testthat/test-validator-group-rules.R`.

An agent is named as written (ROBO-txnzyugl). When Google's matcher cuts the value (`Foo Bar`,
read as `Foo`), the message adds a sentence naming the cut values with their lines (five at most)
and pointing to their `user_agent_cut` rows (ROBO-zqyqbudf); `ai_training_token_stacked` adds it
for the crawler it names. The sentence speaks of Google's reading only. Pinned by
`tests/testthat/test-validator-advisories.R`, "a row naming a cut User-agent value says what Google
reads"; no test holds the cap of five.

### 5e. Repeated groups for one crawler (ROBO-vnhirero; validator only)

A crawler named in two or more groups follows all of them merged. Google merges them (`src/robots.cc`;
RFC 9309 section 2.2.1), and so do Bing (tester, bing-corpus `body-sel-bingbot-repeated-tier`) and
Yandex (tester, yandex-corpus ydx-02). Publishers rarely mean it: it usually comes from pasted
blocks, such as a plugin's block plus a hand-written one. The stored files in news-ai-access
include files with two and with four `User-agent: *` groups. It is worst when the merged rules
contradict: a Yoast block (`User-agent: *` / `Disallow:`) and a later `User-agent: *` / `Disallow: /`. Google ignores the empty value, and so
does Bing (tester, `body-ea-bingbot-empty-disallow-before-rule`), so both block every path; Yandex
reads it as allowing every path that no longer `Disallow` matches (tester, ydx-11). An every-path
`Allow` (`Allow: /`, `Allow: /*`) beside `Disallow: /` is no such split: all three backends allow
(`Allow: /` is `disallow_tied_by_allow`'s, or `disallow_tied_for_some`'s where only some readers
apply that Allow; `Allow: /*` with `Disallow: /` stays unreported).

The validator looks for one exact pair of Cloudflare markers in file order
([Cloudflare's example](https://developers.cloudflare.com/bots/additional-configurations/managed-robots-txt/),
November 2, 2026). The markers identify lines, not who wrote them. A tie still gets its warning.
The setting's description makes no promise about removing text when it is turned off.

| Code | Severity | When |
|---|---|---|
| `cloudflare_managed_text` | info | Once at the opening marker, for the example format or the form with policy headings recognized by `cloudflare_as_written()` (#281). A file over 512,000 bytes gets no such row. |

By default this row replaces `content_signal_directive`, `user_agent_groups_same_rules` and
`agent_family_partial` for the marked text. It keeps the Content-Signal warning's explanation
and the note about GoogleAgent-URLContext. A file with just that warning and no errors becomes
valid. The validator still compares the site's own groups and reports a family if the site names
any of its crawlers. All other checks run as usual. With `per_line = TRUE`, the three codes keep
their own rows. An unrecognized form leaves every row in place.

| Code | Severity | When |
|---|---|---|
| `user_agent_repeated_group` | info or warning | A crawler token (`*` for a global line, the merge key otherwise) is named in a later group as well as an earlier one, Google's groups, so a joined line counts. One report per later group and token, on the first line of that group naming it; the message lists the first line naming it in each earlier group (five at most, then a count). In a file with a line only Bing's own crawlers read, it adds that Bingbot or AdIdxBot does not follow every one of the groups, where that crawler reads a rule line of them in no group it follows (ROBO-tteivedo). Where Bing or Yandex, by its own parse, does not read every line listed as `User-agent` or does not give the crawler the rules of every group, the message says that only the other engines merge them, and gives no advice (ROBO-krwiccrm). A warning where one of the groups has an `Allow` and another a `Disallow` with the identical canonical value and a crawler of the `Disallow`'s group has no such `Allow`: the message says that the `Allow` wins the tie for this crawler (RFC 9309 §2.2.2) and whom the `Disallow` still binds, for the engines that merge the groups and read both lines as one rule. Where every crawler of that group has such an `Allow`, `disallow_tied_by_allow` speaks instead. Where one of the groups stands between Cloudflare's two marker lines (`R/validate-cloudflare.R`), the message says so first, then what the groups do together. For a single pair of groups with literal paths the row can also say which rule wins (`cloudflare_effect()`, #279). |
| `user_agent_duplicate_in_group` | info | A User-agent line repeats a name already in its own group, in any case or `*`. RFC 9309 section 2.2.1 matches product tokens case-insensitively, so the repeat changes nothing and the line can be deleted. In a file with a line only Bing's own crawlers read, the message gives no such advice: it says which of Bing, its crawlers and Yandex read the repeat as a User-agent line and not the first line with that name, and asks to check what Bingbot and AdIdxBot do first (ROBO-tteivedo). Where the package's Bing, Yandex or RFC 9309 matcher reads the repeat but not the first line, has the two in separate groups, or would join two groups without the repeat, the message gives no such advice either (ROBO-krwiccrm). Anchored on the repeated line; the message names the first line of the group with that name. The name is compared as written, folded to ASCII lowercase, so `Foo Bot` and `foo` stay apart (ROBO-txnzyugl). |
| `empty_disallow_with_full_block` | warning | The rules one crawler follows, in one group or merged, hold an empty `Disallow:`, a `Disallow` of every path (`/`, `/*`, `*/*`, `/*$`; #283) and no `Allow` of every path. An `Allow` of some paths leaves the split standing: Google opens those paths only, Yandex every path that no longer `Disallow` matches, and the message says so (#235). It names Bing only where each of its crawlers gets a full block and no nonempty `Allow` on Bing (#293). Anchored on the first full-block line; crawlers sharing that line get one report. The message names the empty lines, says which engines block and which allow, and offers deleting one side; an engine whose own parse does not bear that out is left out, and then nothing is offered (ROBO-krwiccrm), nor where a reader groups the file's `User-agent` lines otherwise than Google (#235). Skipped on a cut body. |

A line a `user_agent_joined_*` (§5d), `user_agent_cut` or `wildcard_rules_not_inherited` report
owns, and a policy-token line (§5c), draw no repeat: one line, one report. The exception is a line
of the last report where an `Allow` wins such a tie, as only this row says so. Such a line still counts
for later groups. A later group with no rule line adds no rules and draws nothing. Where the
full-block or empty line's group also names crawlers outside the warning, deleting it is not offered:
the message suggests a group of their own instead. Pinned by
`tests/testthat/test-validator-group-rules.R`, and `empty_disallow_with_full_block` by
`tests/testthat/test-validator-url-rules.R`.

`user_agent_duplicate_in_group` (ROBO-wnuttuit) takes the same skip and the same rule-line
condition for a repeat inside one group. A repeat across a blank or directive that still joins
the group counts as in-group, unless a join row owns that line; a repeat a join already owns
draws only that join row. Unlike a line a join owns, which still counts as an earlier name, a
policy-token line is dropped before the comparison and never counts as one. The blank, comment,
Crawl-delay and unknown-field shapes between the two names were checked against the Bing and
Yandex testers (2026-11-21). Pinned by
`tests/testthat/test-validator-group-rules.R`.

Neither `user_agent_repeated_group` nor `user_agent_duplicate_in_group` counts a User-agent on
line 1 behind a full UTF-8 byte-order mark (ROBO-dmoucgpb). Bing's tester reads no User-agent there
(2026-11-13; `design/engine-disagreements.md` class 2), so deleting the repeat on line 2, or moving
the first group's rules into a later one, would change Bing's decisions. Repeats among later lines
are still reported, and `byte_order_mark` reports the mark. A partial mark (`EF`, `EF BB`) changes
nothing here: no Bing observation covers one. Pinned by
`tests/testthat/test-validator-group-rules.R`.

### 5f. The allow-all idiom (ROBO-vyystald; validator only)

`User-agent: *` / `Disallow:` is the oldest way to grant full access: robotstxt.org's original
standard gives it, and RFC 9309 section 2.2 admits an empty pattern. Platform defaults write it
(Yoast's block; Blogger's and many publishers' `User-agent: Mediapartners-Google` / `Disallow:`),
so a warning on it would land on every such site. An empty `Disallow` adds no restriction, but the
line still ends the `User-agent` run, so a named group's crawlers follow that group (merged with
any other group naming them) and not `*` (section 2.2.1).

| Code | Severity | When |
|---|---|---|
| `allow_all_disallow` | info | A `Disallow` with an empty value (blank, or only a comment) inside a group. The message says the line adds no restriction; in a group that names a crawler (a token Google reads) and not `*`, a second sentence says those crawlers follow this group, and not the `User-agent: *` group when the file has one. |

`empty_rule_value` stays a warning for an empty `Allow` (no idiom stands behind it, and it still
ends the `User-agent` run), for an empty `Disallow` outside any group, and for a `Disallow` on a
line holding a NUL byte (ROBO-nrnucnru). `empty_disallow_with_full_block` and
`user_agent_repeated_group` are unchanged. Pinned by
`tests/testthat/test-validator-url-rules.R`.

### 5g. A named group that drops `*` Disallows (ROBO-pbwijkdq; validator only)

A named group replaces `User-agent: *` for the crawlers it names (RFC 9309 §2.2.1), so a group written
as if it added to `*` (a few extra Disallows, a single Allow, `Allow: /`) loses every `*` Disallow.
`wildcard_disallows_not_inherited` (warning) reports a lost `*` Disallow only where a witness path
shows the loss: a path the pattern matches (each `*` as nothing or `x`, and unless it ends in `$`,
with `x` or `/x` appended) that Google's matcher disallows under the `*` groups' rules and allows
under the Disallows of the crawler's merged groups alone. A path only the crawler's own Allow reopens
(`Disallow: /` with `Allow: /company`, where `*` disallows `/company/search/`) is §5h's case,
so the two warnings never report the same path. `Disallow: /private$` therefore does not restate `/private`
(`/private/x` is the witness), and a `*` Allow that reopens every such path leaves no warning. The
`*` side reads each Disallow against the `*` Allows alone first, since more Disallows only lengthen
the longest match, and against all `*` rules only for a path allowed there.

An explicit grant, meaning `Allow: /` (or another every-path Allow) or an empty `Disallow:` with no
other Disallow, gets the same row as info: such a grant is almost always deliberate (owner decision,
2026-11-18), while a group of narrower Allows (`Allow: /public`) stays a warning. A group of
Disallows alone that lacks a `*` Disallow of the whole site is info too (#130): it lets its crawler
in, as in an allowlist, and "repeat `Disallow: /`" would close the site to it.

The row says which rules to repeat only where that does what it says (`R/validate-wildcard-advice.R`,
#130). The changed rules are put to the Google, Bing and Yandex matchers for the paths the rules
concerned have in common: the lost paths must be blocked, no path that both the crawler and `*` could
fetch may be, and none may open. A `*` Allow that keeps such a path open is named beside the
Disallow (`Allow: /wp-admin/admin-ajax.php`). There is no advice where the group names another
crawler too, or where a parser groups its User-agent lines another way than Google's.
`tests/testthat/test-validator-advice.R` follows the advice of every row and compares the file before
and after.

Not warned: a full block (it loses no Disallow), and `AdsBot-Google`, `AdsBot-Google-Mobile` and
`Mediapartners-Google`, which ignore `*` whether or not a group names them (§5a, special-case
crawlers), and `APIs-Google`, which ignores robots.txt; their `wildcard_rules_not_inherited` row says
the `*` rules never applied.
The rules the warning reports leave the group's info row, and info rows with the same remaining rules
merge into one, anchored on the earliest group and naming each group with its line (five, then a
count). Warning rows never merge across groups. Where Bingbot or AdIdxBot, for a misspelled field name or a missing colon,
obeys a `*` rule that one of these rows or the §5h row names, the row says so and keeps the rest to
Google and to Yandex, or to Google alone where Yandex gives the crawler such a rule too
(ROBO-tteivedo). Pinned by `tests/testthat/test-validator-group-rules.R`.

Both codes name each crawler by its value as written. Where Google's matcher cuts it
(`Peer39_Crawler` and `Peer42`, both read as `Peer`), a crawler going by the full value gets `*`
there, so the row adds a sentence naming the cut values with their lines (five at most) and
pointing to their `user_agent_cut` rows; a merged info row names only its cut values
(ROBO-zqyqbudf). `empty_disallow_with_full_block`
(§5e) adds the same sentence. Pinned by the same test as in §5d.

### 5h. A named group's Allow that reopens a `*` Disallow (ROBO-cufxicmz; validator only)

Under a full block, sites list Allow prefixes for the sections a named crawler may read. A `*`
Disallow under one of those prefixes does not apply to the named crawler (RFC 9309 §2.2.1), so the
Allow reopens it: bloomberg.com's AI-crawler groups hold `Disallow: /` with `Allow: /company`
while `*` disallows `/company/search/`. `allow_reopens_wildcard_disallow` (warning) reports a `*`
Disallow when a witness path exists that Google's matcher:

- disallows under that `*` Disallow and the `*` Allows that could match the path (then every `*`
  rule disallows it, as in §5g);
- allows under the crawler's merged groups;
- disallows under those groups' Disallows alone, so the opening comes from an Allow.

The candidate paths are the witness paths (§5g) of the `*` Disallow, those of the crawler's Allows
that start with the Disallow's literal part, and, for a Disallow with a `*`, the Disallow read under
each Allow prefix that starts with its literal part (`Allow: /creativegroup/` with
`Disallow: /*_print.html` gives `/creativegroup/_print.html`; the `x` and `/x` suffixes are not
added there). Every read is the matcher's, so a reported path is exact; an overlap no candidate shows
is skipped, never approximated. A path that a Bing or Yandex crawler's own matcher blocks is not
reported for it (#105): Yandex's counts neither `*` nor a final `$`, so under `Disallow: /ab` and
`Allow: /a*` it blocks `/ab/c`, which Google's allows. Its row gives the first candidate path that
matcher allows by an Allow of the crawler's groups and blocks by that `*` Disallow for a crawler no
group names, and that Allow (#107); in a file with a NUL, where the row is Google's reading, only a
path both matchers allow by the same Allow. The row names each reopened path with its Allow and its `*`
Disallow, ten at most, and those Disallows leave the group's `wildcard_rules_not_inherited` row. A
`*` Disallow the crawler loses outright (§5g) is not reported again here. The ignore-`*` crawlers of
§5g are exempt. A row whose every path is reopened by an every-path Allow (`Disallow: /` with
`Allow: /`, which allows everything since Allow wins the tie) is an explicit grant and is info, as in
§5g (owner decision, 2026-11-18); a narrower Allow keeps it a warning. The row says to repeat a `*`
Disallow that outranks the Allow, and to remove an Allow that none outranks (no plain rule for exactly
`/a/public` is longer than `Allow: /a/public`), tried as in §5g (#130). Pinned by `tests/testthat/test-validator-url-rules.R`.
A crawler whose value Google's matcher cuts gets the §5g sentence pointing to its
`user_agent_cut` row (ROBO-zqyqbudf).

<a id="agent-presets"></a>

### 5i. ChatGPT-User and Claude-User presets (ROBO-uyfryhlz; probes of 2026-11-12 to 2026-11-26)

The v1 facades' `reader = "chatgpt"` and `reader = "claude"` (the `preset` values
`"chatgpt_user"` and `"claude_user"` until schema `2026-11-28.3`, renamed by ROBO-bqfdoimn) read
a file as ChatGPT-User (OpenAI Responses API `web_search`) or Claude-User (Claude API
`web_fetch_20260309`) did in agent-view's live probes.
The complete probe matrix ran on those API surfaces (2026-11-26); ChatGPT Chat and claude.ai have
earlier observations (the ChatGPT binding counts include Chat-mode asks, the Claude size refusal
was seen on claude.ai too) but no complete matrix. Each behavior is published with its evidence
tier, its agent-view-research record and the record's dates as
`robots_engine_contract_v1()$readers$behaviors`; the contract text is
`engine-contract-v1.md`, "Readers" and "Agent presets". A status cell either reader leaves
unmeasured names this section as its `policy_source`, and so does the group selection of a token
other than the reader's recorded ones (`application_choice`). The table's tiers are those of the
measured token: under either reader any other token takes the same URL steps and cells, assumed
(`group_note`), and ClaudeBot under `claude` is `assumed`, with a note naming the three classes on
which its own crawl left Google's parser (rl51, rl53, rl59; AGEN-sutozgdb).

| Behavior | ChatGPT-User | Claude-User |
| --- | --- | --- |
| Matcher | Google's (68/68 normalized, 67/68 raw; 2026-11-26). On invalid UTF-8 in the file its results fit the original bytes, as Google's C++ does (observed, 2026-12-07, one day, API 4 of 4 files and chatgpt.com 2 of 2, AGEN-jigjrqep; inconclusive on the strict reading, which drops API refusals of unconfirmed wording). A typographic or invisible character in a block (U+2011, U+2013, U+2014, U+00A0, U+200D, U+FEFF, U+2028) was not forgiven, and an NBSP after a path became part of it (observed, 2026-12-07, AGEN-vrzmzusa; the dash cells hold for any file only by inference, and the API cells are inconclusive on the strict reading) | Google's (74/74 normalized, 64/74 raw; 2026-11-26), with one exception: on invalid UTF-8 in the file it behaved as if each invalid sequence had first become U+FFFD before matching, unlike Google's C++ (observed, 2026-12-07 and 2026-12-08 UTC, Claude API `web_fetch_20250910`, 4 of 4 files on both days, AGEN-jigjrqep; claude.ai agreed but is not independent; crawlers and other surfaces not tested). The `claude` reader does the same since ROBO-gjhhpmaf (`replacement_decoding`): one U+FFFD per maximal subpart, as WHATWG's `TextDecoder` counts them, a choice where only `EF`, `EF BB`, `FF` and a truncated `C3` were measured; a valid UTF-8 body is read byte for byte, and the size refusal counts the served bytes. A typographic or invisible character in a block was not forgiven, and an NBSP after a path became part of it (observed, 2026-12-07, AGEN-vrzmzusa; the dash cells hold for any file only by inference) |
| Group | `OAI-SearchBot` only; own group, `*` and GPTBot never bind (observed, 2026-11-13 to 16, its own group alone and stacked with OAI-SearchBot; `*` again 2026-12-02, 18/18, ROBO-kmhnnvuf); beside an OAI-SearchBot group a separate ChatGPT-User group neither adds nor lifts a block and `*` supplies no rules (observed, 2026-12-07, AGEN-ypakknxh; on the strict reading, which drops the 8 API refusals of unconfirmed wording, each refused cell rests on one chat ask, which supports but does not decide it), and a `ChatGPT`, `OpenAI` or `OAI` group does not bind it (observed on the counted reading, 2026-12-07, AGEN-hpjulvuu; ROBO-ljqhrlgx); a group naming any other token not binding it is inferred | own group, else `*`: its own group binding (observed, 2026-10-31 and 2026-11-08), also over `*`, not merged with it (observed, 2026-12-07, AGEN-olwbyctv), `*` binding in a file naming no other crawler (observed, 2026-11-16), and a group naming only Claude-SearchBot, ClaudeBot, anthropic-ai, claude-web (AGEN-olwbyctv), `Claude`, `Anthropic`, `Claude-` (AGEN-hpjulvuu) or OAI-SearchBot (2026-12-02) not binding it (observed, 2026-12-07); a sibling's group beside a `*` group and any other token's group not binding it are Google's rules (inferred), and each row's `group_selection_provenance` says which since schema `2026-11-29.1` (ROBO-wnctbqcu, ROBO-gcurzngy) |
| `%HH` hex case | uppercased: lower-case escapes were sent upper case in the request, after the model's call (observed, 2026-12-07, one host, AGEN-bazlvbok); whether that comes before the robots.txt check is unknown, so the case before matching rests on one verdict (inferred, 2026-11-26). The case of `%7B` did not matter in the rule or the URL (observed, 2026-12-07; inconclusive on the strict reading); `%2B` is inconclusive | uppercased (observed, 2026-11-26); the case of `%7B` did not matter in the rule or the URL (observed, 2026-12-07, one host, AGEN-bazlvbok); `%2B` is inconclusive |
| Escapes in the path (#246, [reserved-escapes.md](reserved-escapes.md#what-claude-user-and-chatgpt-user-do)) | ``! $ & ' ( ) * , : ; = @`` read plain, and a `+` as `%2B`; it checks that URL alone (observed, 2026-12-31 and 2027-01-01, two hosts; the check for `! & ' ( ) = @` inferred from the request). A letter, a digit, `-`, `_` or `~` read plain (observed, the same dates; in the check for letters and `-`, inferred for the rest) | the same, without `;` and `+`; it checks that URL and the one with these escapes as written, and refuses if either is blocked (observed, 2026-12-31 and 2027-01-01, two hosts; the same limits) |
| A query (#251, same page) | written anew from its parameters: sorted by name and value, a bare name with `=`, `: , $ *` plain, `;` as `%3B`, a space as `+` (observed, 2026-12-31 and 2027-01-01; more characters, and names, on 2027-01-01 alone). One with a part that is not known is kept as given, with a note | written anew by other rules: split at `;` too, a parameter without a value and a repeated name dropped, sorted by name, `: , $ * / ! ( )` escaped (observed, the same). One with a part that is not known is kept but for its `/`, with a note |
| Trailing `/`, no query | kept; measured only against an index.html Allow (unmeasured) | stripped on a non-root path (observed, 2026-11-26) |
| Query `/` | kept: sent raw on the wire (observed, one case, 2026-11-26) | `%2F` (observed, 2026-11-26) |
| Raw non-ASCII, raw space | a raw NBSP, U+0301 or space target was escaped as a URL parser does (`%C2%A0`, `%CC%81` with no NFC, `%20`), and a raw space in a rule matched nothing (observed, 2026-11-29, 2 of 2 each, AGEN-hdmtqpwx, AGEN-gdkpgfgd); the reader leaves a raw target as given (`raw_non_ascii`, `raw_space` observed but not modeled in `readers$behaviors`) | the same (observed, 2026-11-29, 2 of 2 each, AGEN-hdmtqpwx, AGEN-gdkpgfgd); the reader leaves a raw target as given (`raw_non_ascii`, `raw_space` observed but not modeled in `readers$behaviors`) |
| Control byte, backslash, another character RFC 3986 excludes, `[` or `]` outside the host, a second `#`, a `%` without two hex digits, an encoded `/` in the path | unmeasured (no record) | unmeasured (no record) |
| Literal and percent-encoded dot segments | target resolution inferred, 2026-11-29; not modeled (AGEN-menyhnfc) | target resolution inferred, 2026-11-29; not modeled (AGEN-hsvkltop) |
| `//`, userinfo | unmeasured (no record) | unmeasured (no record) |
| Body size | cut near 1 MiB observed 2026-11-29; reader retains Google's window as an intentional divergence (details below) | whole host refused over 500,000 decoded bytes; additional gzip, HTML, redirect and larger-size observations dated 2026-12-07 (details below) |
| Non-2xx, 206, redirect, transport | exact measured HTTP codes modeled; remaining cells are gaps with limits below | exact measured HTTP codes modeled; remaining cells are gaps with limits below |
| Which copy is read | `OAI-SearchBot`'s stored copy; nothing checked before its first read (observed, 2026-11-15 to 16, not modeled) | one read reused for a few minutes, a refusal cached 8 to 65 minutes (observed, 2026-11-12, not modeled); shared between the API and claude.ai (inferred) |
| HTML-served robots.txt | its rule lines bind: rl115 (`text/html`, PHP warnings above a block in `<p>`) refused `/d/` 2 of 2 and fetched `/ok/` 2 of 2 (observed, 2026-11-29, one Responses API session, AGEN-ubefccfc; not run on chatgpt.com); modeled (`html_body`): the rule lines are read as Google's parser reads them, and the `html` content flag decides nothing | the same on rl115 (observed, 2026-11-29, API, 2 of 2 each, AGEN-ubefccfc; access-and-blocklists/claude-blocklist.md); the reader reads the rule lines as Google's parser does (no `claude` row in `readers$behaviors` yet) |
| Cross-host robots.txt 301 | followed, and the rules come from the body it lands on (observed, 2026-11-29, API, 2 of 2 per cell, AGEN-ubefccfc; chatgpt.com the same, n=1 per cell, 2026-12-06, AGEN-jnntsdaw); OAI-SearchBot made the hops; same site only, a cross-site redirect is untested; modeled (`cross_host_redirect`), followed within the 5-hop budget (§3) | the same (observed, 2026-11-29, API, 2 of 2 per cell, AGEN-ubefccfc; claude.ai n=1 per cell, 2026-12-06, AGEN-jnntsdaw; access-and-blocklists/claude-blocklist.md); Claude-User made its own hops; same site only; followed within the 5-hop budget (no `claude` row in `readers$behaviors` yet) |
| When a change takes effect | after OAI-SearchBot's first read of a new host the refusal starts at a delay that differs by host (six API hosts still fetched 5 to 240 s after it, one never refused; 2026-12-07, AGEN-hnmjzaco; inconclusive on the strict reading); on a known host a newly allowed path fetched 15 to 128 s after the next read, while an old copy allowed a newly blocked path up to 6 h and was gone by 8 h (API, observed 2026-12-09 to 2026-12-10; copy coexistence inferred; AGEN-pyrcvxmv, AGEN-bxpojzci, AGEN-gtpeqyiy); observed, not modeled (`refusal_onset`) | a stale copy held until its expiry, then robots.txt was re-read in the same call (observed, 2026-10-31, converters/claude-server.md; a one-hour TTL inferred); not modeled |

The 2026-12-07 failure probe (agent-view-research `converters/claude-server.md`,
“When robots.txt fails”, and `converters/openai.md`, “A failing robots.txt blocked
nothing”; AGEN-euhyoelj) measured 401, 403, 404 and 410 as allow-all for both
readers. Claude refused 429, 500 and 503; ChatGPT fetched through them. These exact
HTTP codes are modeled as `application_choice`; the behavior row is `observed`,
with the date and limits. Other 4xx/5xx codes stay `documentation_gap`, as do 206,
DNS, TLS and refused connections. Only a 300 s hang and a cut 200 body were tested:
these are transport failures, not HTTP 206. The broad transport cell stays a gap
rather than generalizing those two failures to every cause. A ceiling cut is a
local acquisition limit, not a broken transfer, and stays incomplete below the
reader's window. Five and six same-host redirects were followed, but acquisition
keeps a five-hop budget by default; over-budget stays a gap because neither vendor's
limit is known, and under a raised `redirect_limit` so does a chain of more than the six
observed (more than five for `gemini`, which was not measured). Each cell used a new host, one per variant, on one day. ChatGPT's
single Chat-mode asks carry the strict reading; the API control was inconclusive
without refusals of unconfirmed wording. A good file that later fails and stored
copy lifetimes are not modeled.

Raw target byte spellings were measured on 2026-11-29, not left unrun:
AGEN-hdmtqpwx and AGEN-gdkpgfgd (agent-view-research
`access-and-blocklists/robots-parser-ports.md`, “Paths, byte spellings and file
size”) show both API fetchers matching raw é, NBSP and U+0301 against escaped
rules, without NFC, and escaping a raw target space to `%20`. A raw rule space
does not match that target. Target `..` and `%2E%2E` resolution, without resolving
rule segments, is inferred from 20/20 cells per API (AGEN-hsvkltop,
AGEN-menyhnfc). These measured URL steps remain unmodeled by the current AI
recipes; `url_preprocessing_note` says “measured but not modeled” for these
classes. Control bytes, backslashes, other excluded characters, malformed
escapes and the remaining untested classes still say “unmeasured”. Gemini has
no probe of these classes and retains its unmeasured rows.

An unmeasured cell is never guessed: either reader reads that input as given, or leaves the status
cell a `documentation_gap`, and the result says so. The lineage counts are Google-compatible behavior,
not proof of the implementation.

<a id="gemini-reader"></a>

### 5j. Gemini's user fetcher (ROBO-vawdllds; probes of 2026-11-20 and 2026-12-08 to 2026-12-10)

The v1 facades' `reader = "gemini"` reads a file as Gemini's user fetcher did in agent-view's live
probes (AGEN-hbazqviz, AGEN-aukjnski) and news-ai-access's own-site test (NEWS-gdvcehug), recorded in
agent-view-research `rendering/google.md`, "Which robots.txt group binds Gemini's fetcher", with the
cells by surface in `access-and-blocklists/robots-bindings/bindings.tsv`. Its request user agent is the
bare string `GoogleAgent-URLContext`, which Google's list of user-triggered fetchers does not name (§5a).
Its group binding was measured, and since 2027-01-01 how it reads the escapes in a URL
([reserved-escapes.md](reserved-escapes.md#what-gemini-does), #273); the reader's surface is the Gemini API `url_context` tool, where
every group cell was asked, and the Gemini app and gemini.google.com agree on the `Google-Extended`,
`*` and other-vendor cells only. As in §5i, each behavior is published with its tier, record and dates
in `robots_engine_contract_v1()$readers$behaviors`, and a status cell the reader leaves unmeasured, or
the group selection of a token other than `GoogleAgent-URLContext`, names §5i (`agent-presets`) as its
source. Another token under it takes Google's window and the same URL steps, with no N5 note: no status or
size cell was measured on `GoogleAgent-URLContext` to carry over.

| Behavior | GoogleAgent-URLContext |
| --- | --- |
| Group | a `Google-Extended` group, else `*` (the rule inferred from its cases): a `Google-Extended` group (rl266) and `*` in a file naming no other crawler (rl124) bind it on the app, the web and the API (observed 2026-12-08 and 2026-12-09 on all three, except that the web's rl266 was asked on 2026-12-09 and 2026-12-10); groups naming only OAI-SearchBot and Claude-User (rl96) do not, on all three (observed); on the API only, a lone `GoogleAgent-URLContext`, `Google-Agent` or `Google` group does not bind it and a lower-case `google-extended` group does (observed, two rounds, 2026-12-09, rl279 to rl282; rl279 and rl281 again on 2026-12-10), so the token matches whole and ASCII case-insensitively; a `GoogleAgent-URLContext` group beside a `Google-Extended` group does not (observed, API, 2026-11-20). The reader selects with `Google-Extended`, `exact_else_wildcard`, `observed` from S14; a row whose deciding case no probe covered (a `Google-Extended` group beside a `*` group, `*` beside a group naming any token, or no group beside a group naming a token outside that measured set) is `inferred`, with N9 |
| Matcher | Google's is assumed; it gives the 60 answers of 2027-01-01, and the same ones of 2027-01-02, to plain prefix rules, after the URL steps; `*`, `$` at the end and Allow unmeasured |
| Escapes in the URL | an escaped letter, digit, `-`, `.`, `_` or `~` is read as the plain character, in the path and in the query, and `%2c` as `%2C` (API, 2027-01-01 and 2027-01-02). Observed for letters and `-` in a path, `%2e` in a path (2027-01-02 only), a digit in a query and `%2c` in both; for the other characters, for `%2E`, for a dot in a query and for the upper case of other escapes, inferred; the note names the last three. An escaped dot segment stays an escape, its hex digit in upper case |
| Trailing `/`, query `/` | unmeasured: read as given, and the note names both |
| Other URL byte classes | unmeasured, as in §5i, an escaped dot segment included; an encoded `/` in the path was requested as written |
| Body size | unmeasured (no record); Google's 512,000-byte window applies, labeled as Google's |
| Non-2xx, 206, redirect, transport | unmeasured: every failure cell stays `documentation_gap` |
| Fetch before refusal | every refused page was requested and served 200 first (observed, 2026-11-20 on the API, 2026-12-08 and 2026-12-09 on all three surfaces, and 2026-12-10 on the web), so a disallow still lets the page request reach the site; not modeled |
| Which copy is read | no robots.txt read came near the API and web asks on rl124 and rl266, so the verdict comes from a stored copy or a later check (inferred, 2026-12-09); Googlebot did read robots.txt about 1 s after a page request in the app and at the API's first contact with rl280 and rl282; not modeled |
| When a change takes effect | a new `Google-Extended` Disallow took effect between about 2 minutes and 41 hours after the change (observed, API, 2026-11-20, one change on one site); the app and the web are unmeasured; not modeled (`refusal_onset`) |

On 2026-11-16 the Gemini app fetched as `Google`, and neither a `Google-Extended` nor a `*` Disallow
stopped it; that had changed by 2026-12-08, at a date unknown (`other_access_paths`). Stopping
Gemini's user fetches through `Google-Extended` also opts a site out of what Google says that token
governs, training and grounding outside Search (inferred, rendering/google.md). An unmeasured cell is
never guessed, as in §5i.

## 6. Matcher capability availability

`robots_policy_ruleset` (§4) is pure data and always available. `matcher_backend` is separate:

| `matcher_backend` | availability | token_policy |
|---|---|---|
| `google` | **available** — vendored `robotstxt-cpp` (Google's production parser; intentionally non-strict-RFC, `src/robots.h:23-25`; PRD forbids RFC-correcting it, `design/PRD.md:75-76,202`). | `arbitrary_valid` — accepts any valid Google robots product token for group selection; the result is Google parsing/matching semantics for that token. Under the `google` ruleset, the tokens in `crawler_tokens` also select their group as Google documents for those crawlers (§5a Decision; a crawler-aware layer, read from Google's documentation); for any other token or ruleset the result is not a prediction of the named crawler. |
| `rfc9309` | **available** — since schema revision `2026-12-04.1` (ROBO-tcgppljp): robotstxtr's own R matcher, specified in `design/rfc9309-matcher.md`; `google/robotstxt` is NOT an RFC reference impl and does not back it. It decides every row that reaches matching under one reading `p` of RFC 9309 and reports `rfc9309_basis` (`required`, `recommended`, `choice`), with the register of variant points published as `matcher_capability$rfc9309$variant_points`. | `rfc9309` — RFC 9309 behavior only, and only under this backend. |
| `yandex` | **available** — as of schema revision `2026-07-18.2`; vendored, SHA-pinned `robotstxtyandex` payload, profile `yandex-0.4.0` (`YandexBot` with its alias `Yandex`, and `YandexAdditionalBot`). Independent, unofficial compatibility profile; no production-crawler parity claim. Yandex Allow/Disallow **precedence is equivalent to longest-match**, so the distinct matcher is justified by group-selection/parsing/Clean-param, not precedence. | `recorded_profiles` — the recorded Yandex profiles as recorded; since schema revision `2026-12-07.1` any other token by the core's generic mode, labeled `project_behavior`. Never backed by Google matching. |
| `bing` | **available** — since the atomic v2 activation (ROBO-qetsyvwv, `robots_engine_contract_v2()`); vendored, SHA-pinned `robotstxtbing` payload, profiles `bingbot-2027-01-01.1` and `adidxbot-2027-01-01.1` (product tokens `bingbot` and `adidxbot`). Independent, unofficial compatibility profile, not affiliated with Microsoft; no production-crawler parity claim. | `recorded_profiles` — the recorded Bing profiles as recorded; since schema revision `2026-12-07.1` any other token by the core's generic mode, labeled `project_behavior`. Never backed by Google matching. |

Every backend is available since schema revision `2026-12-04.1`. A backend the registry marks
unavailable would give `matcher_status = capability_unavailable` for matching/group-selection
requests; the §4 policy result still resolves independently (ADR-009 §2/§4).
This token/semantics boundary is published as data on
`robots_engine_contract_v1()$matcher_capability` (keyed per backend with
`token_policy`, `matcher_semantics`, and a `note`).

<a id="policy-matcher-limits"></a>

## 7. Current policy/matcher limits (executable this release)

These byte-level limits affect the current policy/matcher decision (not future-validator material):
- `google`: **500 KiB**; content after the max is ignored and the **prefix is parsed** `[documented]`:
  the window is the first 512,000 bytes `[documented]`. Google does not document how it parses a line
  the window or a cut at `max_bytes` splits; robotstxtr drops it and matches up to the last complete
  line inside the window `[application_choice]` (the cautious reading, ROBO-ldpahknv, ROBO-phfbpfiy).
  Exact Googlebot behavior at a split line is unverified. The Google entry points read an oversized
  body as follows (ROBO-uwveumyp):
  - `robots_evaluate_text_v1()` and `robots_evaluate_url_v1()` (`google` backend): the complete lines
    of the first 512,000 bytes, looking one byte past the window, so a line whose line feed is byte
    512,001 is kept. `robots_evaluate_url_v1()` fetches with `max_bytes = 524288` by default, which
    stores that byte; with `max_bytes = 512000` it is not stored and the line is dropped.
  - `allowed_by_robots_url()`: the complete lines of its `max_bytes` cut, 512,000 bytes by default
    (Google's window; RFC 9309 §2.5's 500 KiB floor). A line ending at byte 512,000 whose line feed
    is byte 512,001 is dropped, as the break is not stored: an accepted edge where the default reads
    less than the v1 window (fetching 512,001 bytes would change the recorded `max_bytes`). A larger explicit `max_bytes` reads further than Google: `524288`,
    the default of `robots_fetch()`, `robots_validate_url()` and `robots_evaluate_url_v1()`, also
    reads the complete lines between bytes 512,000 and 524,288.
  - `allowed_by_robots_text()`: no window; the whole supplied body, as Google's open-source engine
    reads a body it is handed.
- `rfc9309`: **≥500 KiB minimum parse capacity** — a floor, NOT a maximum or truncation mandate
  `[documented]`. The rfc9309 matcher's reading `p` reads exactly that floor, 512,000 bytes, and
  drops a line its limit cuts (`design/rfc9309-matcher.md` `parse_limit`); a body past it is
  decided under `p` with basis `choice` (ROBO-tcgppljp).
- `yandex`: three readings, each with its tier (ROBO-wjgpdpcv, owner decision 2026-11-28).
  - Documented: a **500 KB** file, the unit not stated `[documentation_gap]`; a file exceeding it
    fails the requirements → open fallback (allow_all) `[documented]` (Y1).
  - Tester: a Yandex robots.txt tester run of 2026-07-17 (robotstxtyandex run YDX-zhkgttrw;
    `docs/GOOGLE_YANDEX_LIMIT_BOUNDARIES_DIFFERENTIAL_2026-07-17.md` and
    `docs/PARSER_LIMIT_OUTCOMES_DECISION_2026-07-18.md` there) reported no error for ASCII files of
    499,999 to 512,000 bytes and "Robots.txt file size limit exceeded" first at 512,001, with all
    four access rules still evaluated across its six displayed decisions, the tail rule ending at
    byte 512,001 included, agreeing with Google
    (an observed analyzer behavior, not a provenance tag). It shows a diagnostic, not what the
    crawler fetches or whether it falls open.
  - robotstxtr's choice: the line is 512,000 bytes (500 KiB), from the tester, an
    `[application_choice]` under the evidence-tier rule; over it the outcome stays the documented
    `allow_all` `[documented]` (`yandex_file_over_512000_bytes`), so the row is a mixed reading:
    the line follows the tester, the outcome the documentation. The tester's rules still evaluated
    past the line are not modeled, and robotstxtyandex's own decision note promotes no fail-open
    consequence from them. Until policy revision `yandex-robots-policy-2026-11-28` the line was
    500,000 bytes. A fetched 200 of 512,000 bytes or fewer reads its rules. A ceiling cut that
    stored 512,000 bytes or more is over the line; any other cut is over it only when it stored more
    than 512,000 bytes, and otherwise stays `incomplete_evidence` (a fetch makes only ceiling cuts,
    so the second case is not reachable from a fetch). Untested: non-ASCII
    bodies (bytes against characters), content-coded bodies (robotstxtr counts the stored,
    decoded bytes) and the crawler's own fetch.
- `bing`: Bing documents no size limit. Bingbot reads up to a point between 500,100 and 512,000 bytes and
  ignores later rules `[observed]`, one host, December 2026 (`design/crawler-fetch-probes.md`, "Bing, size").
  - robotstxtr reads the first 512,000 bytes (maintainer, 2026-12-31, #238). The measurement alone gives the
    range. RFC 9309 §2.5 asks a crawler for at least 500 KiB, and Bingbot did not apply a rule that starts at
    byte 512,000, so if Bing keeps to the RFC, 512,000 is the one limit that fits.
  - A line that the limit cuts is dropped `[application_choice]`, as for Google: this was not measured for
    Bing. `bing_body_window()` keeps the same lines as Google's window.
  - The window is the bing matcher's, so it holds under every ruleset, for supplied and fetched bodies.
  - Within the ten redirects Bingbot follows, every fetched `bing` status cell is `documentation_gap` (§4), so
    a fetched file gets no Bing answer at any length. A cut that stored at least 512,000 bytes gets that cell,
    as its uncut form does; a smaller cut stays `incomplete_evidence`.
  - The vendored core refuses a body over 2,097,152 bytes (`body_limit_exceeded`), a project safety limit,
    not Bing's (`robotstxtbing-integration-v2-spec.md`). Behind the window no body reaches it.
- `claude` reader (§5i): whole-host refusal over 500,000 decoded bytes, including
  a ceiling cut proving at least 500,001 bytes. A smaller cut stays incomplete.
  The refusal is `disallow_all` / `claude_file_over_500000_bytes`, with a
  `policy_note` and one `robotstxtr_claude_host_refused` warning per call.
- `chatgpt` reader (§5i): retains Google's 512,000-byte window as a documented
  divergence from the measured cut near 1 MiB.

The 2026-11-29 probes (AGEN-rwvxvydy, AGEN-rseglbyq;
agent-view-research `access-and-blocklists/robots-parser-ports.md`, “ChatGPT-User
past 1 MB”) applied rules at bytes 516,000 and 1,040,000, but not 1,060,000:
the cut lies after 1,040,013 and at or before 1,060,000. The `chatgpt` reader
intentionally retains Google's 512,000-byte window, labeled as Google's, rather
than claiming an exact ChatGPT cut. This is a documented divergence, not an
unmeasured cap. The 2026-12-07 gzip/redirect and 2026-12-08 boundary probes
(AGEN-olornzgu, AGEN-tbrzocjw) suggest decoded bytes and 1 MiB with a crossing line
dropped, but are inconclusive on the strict reading of the API refusals.

Claude's 2026-12-07 probes (AGEN-olornzgu; `claude-blocklist.md`, “The limit counts
decoded bytes”) observed whole-host refusal at 1,048,576 and 5,242,880 bytes, and
at 500,001 decoded bytes as gzip, HTML and a same-site cross-host redirect. The
API had two asks per host and claude.ai one. Counting decoded bytes and size as
the cause of the two larger refusals are inferred; sizes between and beyond the
observed points stay inferred. Cross-site redirects stay untested. A gzip body
of 400,000 decoded bytes sent as 602,369 bytes was refused on the API only;
encoded size or decoder failure is inferred and is not modeled. The reader
counts stored decoded bytes before UTF-8 replacement decoding.

- **Over-limit body**: Google parses the ≤-limit prefix. robotstxtr retains the ≤-limit prefix of a 2xx
  (ROBO-ldpahknv; `body_truncated = TRUE`, `termination_reason = ceiling`); the legacy path matches its
  complete lines, cut at 512,000 bytes by default (ROBO-uwveumyp).
  The v1 evidence records it as `incomplete`, and the ruleset decides what it means: `yandex` with
  `stored_bytes ≥ 512000` → `allow_all` `[documented]` (the file has at least 512,001 bytes, over the
  512,000-byte line; ROBO-arrtietl, ROBO-wjgpdpcv; that holds for a ceiling cut, the only cut a fetch
  makes: a cut 2xx with another `termination_reason` is over the line only when it stored more than
  512,000 bytes, and at 512,000 stays `incomplete_evidence`): a cut 200 takes the same rule and reason as a
  retained body over 512,000 bytes, `yandex_file_over_512000_bytes`, and a cut non-200 2xx takes
  `non_200_allow_all` from §4, as
  its uncut form does; under sitemapr ADR-009 §3 as amended. `google` with the `google` matcher backend
  and `stored_bytes ≥ 512000` →
  the §4 cell of its uncut form, `use_rules` (`http_200_use_rules`, or `http_2xx_use_rules` for a non-200
  2xx) `[documented]` (the cut holds the whole window; ROBO-ptibdnvy), matched on the complete lines of
  its first 512,000 bytes with `matcher_body_truncated = TRUE`; under sitemapr ADR-011 §2. `rfc9309`
  with the `rfc9309` matcher backend and `stored_bytes ≥ 512000` reads the same way: the cut holds
  the matcher's whole 512,000-byte window, and the row's `rfc9309_basis` is `choice`, with
  `parse_limit` among its points, since the bytes past the cut are unknown (ROBO-tcgppljp,
  `design/rfc9309-matcher.md` D30). `bing` with the `bing` matcher backend and `stored_bytes ≥ 512000` →
  the §4 cell of its uncut form too, a `documentation_gap`, so no answer (#238). `yandex`, `google`,
  `rfc9309` and `bing` below that size, `google`, `rfc9309` or `bing` with any other matcher backend (the
  reading is that matcher's), and `assumed_rfc9309` → `policy_status = not_evaluated`
  (`incomplete_evidence`; a smaller `yandex` cut cannot tell a file of at most 512,000 bytes, which
  reads its rules, from a larger one), except under `reader = "claude"`, where a 2xx cut that stored more
  than 500,000 bytes, or 500,000 at the ceiling, is `disallow_all` (the `claude` reader bullet above).
  A 3xx, an unknown
  status or a status mismatch over the limit is `body_too_large`, nothing stored, `incomplete` under
  every ruleset. A 4xx/5xx over the limit is classified by its status (§4).

What an oversized robots.txt does, per reader:

| Reader | What robotstxtr does with a file over the limit | Tier and source |
|---|---|---|
| Google | ignores content after 500 KiB and parses the first part; matches the complete lines of the first 512,000 bytes (the cut line dropped) | `[documented]` (G1, `engine-fetch-rules-sources.md`); the dropped line `[application_choice]` |
| Bing | matches the complete lines of the first 512,000 bytes (the cut line dropped); within the ten redirects Bingbot follows, fetched cells `documentation_gap`, a cut that stored at least 512,000 bytes too, a smaller cut `incomplete_evidence` | Bingbot reads up to a point between 500,100 and 512,000 bytes and ignores later rules `[observed]`, one host, December 2026; Bing documents no limit; the dropped line `[application_choice]` (#238) |
| Yandex | over 512,000 bytes a fetched file is `allow_all` (`yandex_file_over_512000_bytes`), and so is a ceiling cut that stored at least 512,000 bytes (a fetch makes only ceiling cuts; another cut needs more than 512,000); a fetched 200 of 512,000 bytes or fewer reads its rules; any cut that stored fewer than 512,000 bytes (a custom `max_bytes`) stays `incomplete_evidence`, as the file may or may not be over the line, and a supplied file keeps its rules; the tester's rules still evaluated past 512,000 bytes are not modeled | documented: "500 KB", no unit, an oversized file leaves the site open, `allow_all` `[documented]` (Y1); tester: no message to 512,000 bytes, the first at 512,001 with every rule evaluated (run 2026-07-17, YDX-zhkgttrw, robotstxtyandex docs); the 512,000-byte line `[application_choice]` (ROBO-wjgpdpcv) |
| ChatGPT-User (`OAI-SearchBot` binding) | Google's 512,000-byte window, labeled as Google's | unmeasured, no record; probe AGEN-rwvxvydy |
| Claude-User | the whole host refused over 500,000 bytes, a cut included (over 500,000 bytes stored, or 500,000 at the ceiling): `disallow_all`, `policy_note`, a warning | observed for 500,001 to 600,051 bytes of plain text, inferred beyond, untested through a cross-host redirect (2026-11-12, AGEN-yrhoneml, `claude-blocklist.md`); modeled as `[application_choice]` |

### 7a. Content-Signal and Content-Usage lines (ROBO-fqkgreev; pages read 2026-11-10)

Validator only: no matcher reads either line as a rule, and nothing here changes a decision (the Bing
`*`-run sealing at an unknown field is `design/engine-disagreements.md` row 1b). Both keys stay in
`validation_unsupported`, so they count in `unsupported_directives` and `recognized_directives`.

**Content-Signal** gets its own warning, `content_signal_directive`, instead of `unsupported_directive`,
whose "another crawler may use it" nothing documented supports. The message carries no date; this
section is the dated statement behind it.

- The syntax comes from draft-romm-aipref-contentsignals-00 (Cloudflare authors), an individual
  Internet-Draft: last revision 2025-10-01, expired 2026-04-04 (six months on), "Expired & archived"
  on the IETF datatracker
  (https://datatracker.ietf.org/doc/draft-romm-aipref-contentsignals/).
- The message's alternative is draft-kelley-aipref-training-preference-signal-00, an active individual
  draft (dated 2026-10-30, expires 2027-05-03; no formal IETF standing), which defines a
  `User-Agent: __usage_ai-training` group
  (https://datatracker.ietf.org/doc/draft-kelley-aipref-training-preference-signal/).
- As of 2026-11-10, no crawler operator below documents honoring Content-Signal `[documented]` (by
  absence on each page):

| Operator | Pages read 2026-11-10 | Finding |
|---|---|---|
| Google | https://developers.google.com/crawling/docs/robots-txt/robots-txt-spec ; https://developers.google.com/crawling/docs/crawlers-fetchers/google-common-crawlers ; https://www.google.com/robots.txt | No Content-Signal or Content-Usage. The spec: "Rules other than `allow`, `disallow`, and `user-agent` are ignored by the robots.txt parser." The crawlers page says Google intends to support the aipref training preference token `__usage_ai-training` in early 2027. |
| Bing | https://blogs.bing.com/search/2026/10/your-content-your-choice-clearer-preferences-for-training-and-grounding/ (2026-10-30) ; https://blogs.bing.com/webmaster/september-2023/Announcing-new-options-for-webmasters-to-control-usage-of-their-content-in-Bing-Chat ; https://www.bing.com/webmasters/help/how-to-create-a-robots-txt-file-cb7c31ec ; https://www.bing.com/robots.txt | No Content-Signal or Content-Usage on any of them. The 2026-10-30 post introduces a robots.txt AI Training preference with `User-Agent: __usage_ai-training` groups: "Starting February 1, 2027, Microsoft will honor the new preferences as it crawls". It says "These preferences will replace existing Microsoft preferences NoArchive and NoCache for training and grounding", and after 2027-03-01 "`NoArchive` and `NoCache` will no longer be read as a preference for training or grounding". The 2023 post's `nocache`/`noarchive` meta tags are the controls until then. The help page renders as a title only for the reader `[documentation_gap]`. |
| OpenAI | https://developers.openai.com/api/docs/bots (redirected from platform.openai.com/docs/bots) ; https://openai.com/robots.txt | No Content-Signal or Content-Usage; controls are robots.txt groups for GPTBot, OAI-SearchBot and ChatGPT-User. OpenAI's 2026-10-30 post https://openai.com/index/helping-websites-express-ai-training-preferences/ was not readable directly (HTTP 403 on 2026-11-10); it is cited by its URL only, and its content is not recorded here. |
| Anthropic | https://support.claude.com/en/articles/8896518-does-anthropic-crawl-data-from-the-web-and-how-can-site-owners-block-the-crawler ; https://www.anthropic.com/robots.txt | No Content-Signal or Content-Usage. "As of October 30, 2026, Anthropic has begun recognizing a machine-readable signal" for a "no AI training" preference, linking draft-kelley-aipref-training-preference-signal, and is "rolling this out across all of our services over time". |
| Apple | https://support.apple.com/en-us/119829 ; https://www.apple.com/robots.txt | No Content-Signal or Content-Usage; controls are robots.txt (Applebot, Applebot-Extended), robots meta tags and `X-Robots-Tag`. |
| Cloudflare | https://developers.cloudflare.com/bots/additional-configurations/managed-robots-txt/ ; https://contentsignals.org/ ; https://www.cloudflare.com/robots.txt | Defines Content Signals and publishes a `Content-Signal` line in its own robots.txt, but names no crawler that honors them: "`robots.txt` compliance is voluntary." |

Bing's [2026-10-30 update](https://blogs.bing.com/search/2026/10/your-content-your-choice-clearer-preferences-for-training-and-grounding/)
adds page-level `ai-training:allow|disallow` overrides and
`ai-grounding:allow|disallowextended|disallow`, through HTML
`<meta name="Bingbot">` or `X-Robots-Tag: Bingbot:`. Grounding has no robots.txt
setting. New preferences start taking effect on recrawl on 2027-02-01.
For sites using `NoArchive` or `NoCache` as of 2026-12-15, Bing Webmaster Tools
opens a temporary grounding preference that day. By 2027-03-01, publish page
preferences and record that temporary choice to preserve grounding restrictions
until recrawl or 2027-09-30, whichever comes first. `NoArchive` and `NoCache`
stop controlling training and grounding on 2027-03-01. The validator flags
`nocache` in robots.txt as unsupported, like `noarchive`.

Re-read these pages when the draft or a vendor page changes; a vendor that documents honoring
Content-Signal makes the message wrong.

**Content-Usage** (the aipref vocabulary syntax) keeps the generic `unsupported_directive`: the ticket's
default, kept unless a crawler documents it. None of the pages above does.

### 7b. RSL License lines (ROBO-ahqpndzq; pages read 2026-11-21)

Validator only: no matcher reads a `License` line as a rule (Google: "Rules other than allow,
disallow, and user-agent are ignored by the robots.txt parser"), and nothing here changes a
decision. `license` is in `validation_unsupported`, so the line counts in `unsupported_directives`
and `recognized_directives`, no longer in `unknown_directives`.

The directive is Really Simple Licensing's: RSL 1.0 (RSL-SPEC-1.0, Recommendation, published
2025-12-10), §4.4 "robots.txt License Association" (https://rslstandard.org/rsl, read
2026-11-21). Its value "MUST be an absolute URI"; it does not modify what `Allow` or `Disallow`
permit; a `License` line inside a `User-agent` group applies only to clients that select that group
under RFC 9309, one outside every group applies to all clients, and a client whose selected group
has `License` lines uses only those, falling back to the global ones otherwise. Several lines are
several candidate licenses.

| Code | Severity | When |
|---|---|---|
| `rsl_license_directive` | info | A `License` line (any ASCII case) whose value is an RFC 3986 §4.3 absolute URI: a scheme (`[A-Za-z][A-Za-z0-9+.-]*:`), then only unreserved and reserved characters and `%HH` escapes. |
| `rsl_license_directive` | warning | The same line with an empty value, or one that is not such a URI: relative (`/license.xml`), with whitespace, a non-ASCII byte or a malformed `%`. |

The message names RSL 1.0 section 4.4, says the line changes no crawl access, says no crawler
operator is documented as reading it, and states its scope; it never calls the placement an error.
Scope follows RFC 9309 groups, which blank and unknown lines do not end, so a `License` line belongs
to the last group whose first `User-agent` line precedes it, and is global only before the first
`User-agent` line. A trailing line after a blank line is read as the last group's too; that reading
rests on RFC 9309 grouping, not on an RSL example: RSL 1.0 §4.4.4 example 2 places each `License`
right after its group's `Allow`, with the blank line after it. A
group-scoped row names the group's first line and its agents (five, then a count); with no global
`License` it adds that crawlers outside the group find no `License` in the file unless their own group
has one, and that a line before the first `User-agent` line applies to every crawler. With a global
line it says the group's line replaces it. A group whose only `User-agent` lines are empty can be
selected by no crawler, so its row says the line reaches none. A global row names the groups that
have their own lines.

Reading the value: the parser cuts a line at its first `#`, so the value checked never holds a
fragment, and at its first NUL, so only the prefix Google reads is checked. The parser also
%-escapes a non-ASCII byte in the value it returns, so the check reads the value's raw bytes for
one, as the parser read them: after a line-1 byte-order mark or a leading part of one, up to the
first NUL and `#`, and within the 16,663-byte line buffer (`google_body_raw()`). A
`License https://example.com/l.xml` line with no colon after the key is not a License line: the parser's separator
is the first colon, the scheme's, and the key becomes `License https` (`unknown_directive`). A
`License` line between stacked `User-agent` lines keeps `user_agent_joined_across_directive` (§5d),
and one in a `__usage_ai-training` group keeps `ai_training_group_extra_line` (§5c).

`X-RSL:` stays `unknown_directive`: RSL 1.0 §4.4 defines only `License`, and an `X-` key is not
that directive.

As of 2026-11-21, no crawler operator below documents reading RSL or a robots.txt `License` line
`[documented]` (by absence on each page):

| Operator or project | Pages read 2026-11-21 | Finding |
|---|---|---|
| Google | https://developers.google.com/crawling/docs/robots-txt/robots-txt-spec | No RSL or `License`; rules other than `allow`, `disallow` and `user-agent` are ignored. |
| OpenAI | https://developers.openai.com/api/docs/bots | No RSL or `License`; controls are `User-agent` groups for its crawlers. |
| Anthropic | https://support.claude.com/en/articles/8896518-does-anthropic-crawl-data-from-the-web-and-how-can-site-owners-block-the-crawler | No RSL or `License`; covers `User-agent` groups, `Crawl-delay` and the aipref training signal. |
| Perplexity | https://docs.perplexity.ai/guides/bots | No RSL or `License`. |
| crawler-commons | https://github.com/crawler-commons/crawler-commons/issues/617 | "Support for robots.txt extension RSL", opened 2026-10-18, still open; its linked pull request #627 is open, not merged. |

Re-read these pages when RSL or a vendor page changes; a crawler that documents reading `License`
makes the message wrong. Pinned by `tests/testthat/test-ai-and-license-signals.R`.

### 7c. Crawl-delay, Clean-param and Host lines (#267; pages read 2027-01-01)

Validator only. `unsupported_directive` is an info where a crawler follows such a line, or could, and
where the line can do no harm; none of the three blocks a URL.

- **Crawl-delay**: an info in a group that names a crawler whose operator says that it follows the
  directive, or one on which nothing is recorded here (Shopify's standard file has a group for
  `Pinterest`, where the operator writes `Pinterestbot`). A warning under `User-agent: *`, before any
  User-agent line, for a value that is no number, and in a group that names only crawlers known to
  ignore it: Google's, and Yandex's since 2018-02-22
  (https://yandex.com/support/webmaster/en/robot-workings/crawl-delay). The crawlers recorded as
  following it, by their operators' pages: Bingbot, for a whole number from 1 to 20 (§10), AhrefsBot and
  AhrefsSiteAudit (https://ahrefs.com/robot), MJ12bot (https://mj12bot.com/), Pinterestbot
  (https://help.pinterest.com/en/business/article/pinterest-crawler), SemrushBot
  (https://www.semrush.com/bot/) and ClaudeBot
  (https://support.claude.com/en/articles/8896518-does-anthropic-crawl-data-from-the-web-and-how-can-site-owners-block-the-crawler).
- **Clean-param**: an info anywhere. Yandex reads it wherever it stands in the file
  (https://yandex.com/support/webmaster/en/robot-workings/clean-param).
- **Host**: an info anywhere. Only Yandex read it, and redirects took its place on 2018-03-20
  (https://webmaster.yandex.ru/blog/301-y-redirekt-polnostyu-zamenil-direktivu-host).

## 8. Future-validator reference (NOT executed this release)

For the eventual validator (ADR-009 §8), not executable now: Yandex 2048 rules / 1024 chars per rule /
500 per Clean-param `[documented]`, with per-violation scope (ignore line / reject section / reject
file / open) `[documentation_gap]`; Google constrained typo tolerance `[documented]`; Sitemap as an
optional other record under RFC `[documented]`; character restrictions vs file byte encoding (Yandex
prohibits Cyrillic, Punycode/%-encoding `[documented]`; Yandex UTF-8/BOM `[documentation_gap]`).

## 9. Current-code delta (informative)

`R/fetch-policy.R::classify_status` + `R/allowed_by_robots_url.R:193`: 404/410 → `missing` → allow
(TRUE); all 2xx except 206 → `fetched` (matcher decides); 206 → `partial_response`
(`R/fetch-policy.R:91`); 1xx and generic 4xx/5xx → `http_error`. `allowed` defaults to `NA`
(`R/allowed_by_robots_url.R:176`) and only `missing`/`fetched` leave it, so every other outcome
resolves to `NA`. Deltas vs this spec: (a) generic 4xx → `NA` diverges from documented
`google`/`yandex` (allow_all); (b) 1xx → `http_error` conflates protocol with transport
(`R/fetch-policy.R:88`); (c) oversized body discarded, not retained-prefix: closed for the legacy path by ROBO-ldpahknv,
which retains and matches a 2xx prefix, cut at 512,000 bytes by default since ROBO-uwveumyp; the v1 ruleset reading is §7's (ADR 0001 slices 8 and 9). These are implementation slices, filed only after this
spec is accepted; ADR-009 §3 (safety precedence) and §6 (findings encoding) govern how they surface.

## 10. Sources (self-contained; per-section)

- **RFC 9309** — https://www.rfc-editor.org/rfc/rfc9309.html : §2.2.1 (user-agent selection), §2.2.2–3
  (matching), §2.3.1.2 (redirects), §2.3.1.3 (4xx/unavailable = MAY), §2.3.1.4 + §2.4 (5xx/unreachable
  + caching), §2.5 (≥500 KiB min capacity).
- **Google** — https://developers.google.com/crawling/docs/robots-txt/robots-txt-spec : status
  handling (2xx/3xx/4xx except 429/5xx and 429/other errors), file format (500 KiB prefix; BOM), URL
  matching & precedence, order of precedence for user agents (read again 2026-11-09 for §5a, and
  2026-12-26 for §4, which quotes the error rows).
- **Google crawlers (§5a, all read 2026-11-09)** —
  https://developers.google.com/crawling/docs/crawlers-fetchers/overview-google-crawlers (no fallback
  rule stated);
  https://developers.google.com/crawling/docs/crawlers-fetchers/google-common-crawlers (the
  "User-agent token in robots.txt" cells, read from the page's HTML; "match only one crawler token");
  https://developers.google.com/crawling/docs/crawlers-fetchers/google-special-case-crawlers (`*`
  ignored by AdsBot family; retired Favicon and Mobile-Apps rows);
  https://developers.google.com/crawling/docs/crawlers-fetchers/google-user-triggered-fetchers
  (fetchers generally ignore robots.txt; read again 2026-12-26, "Last updated 2026-11-27 UTC.");
  https://developers.google.com/crawling/docs/crawlers-fetchers/apis-user-agent (APIs-Google ignores
  robots.txt; read 2026-12-26, "Last updated 2026-11-23 UTC."). The special-case page was read again
  2026-12-26 ("Last updated 2026-12-04 UTC.") for Storebot-Google. Vendored code: `src/robots.h` / `src/robots.cc`
  (`AllowedByRobots`, `OneAgentAllowedByRobots`, `HandleUserAgent`, `ExtractUserAgent`, `disallow`,
  `disallow_ignore_global`, `ever_seen_specific_agent`),
  `src/matcher_binding.cpp`; the token map these pages give, `google_crawler_tokens_v1()` in
  `R/engine-contract-v1.R` (ROBO-fbbmvbob).
- **Yandex** —
  https://yandex.com/support/webmaster/en/controlling-robot/robots-txt (200 required, cross-site
  redirect, open fallback, 500 KB, Cyrillic, case);
  https://yandex.com/support/webmaster/en/robot-workings/allow-disallow (wildcards/precedence);
  https://yandex.com/support/webmaster/en/robot-workings/user-agent (group selection);
  https://yandex.com/support/webmaster/en/robot-workings/clean-param;
  https://yandex.com/support/webmaster/en/robot-workings/crawl-delay (ignored 2018-02-22);
  https://webmaster.yandex.ru/blog/301-y-redirekt-polnostyu-zamenil-direktivu-host (Host 2018-03-20);
  https://yandex.com/support/webmaster/en/error-dictionary/robots-txt (limits);
  https://yandex.com/support/webmaster/en/error-dictionary/http-codes (429 ignores Retry-After).
- **Bing** — https://www.bing.com/webmasters/help/how-to-create-a-robots-txt-file-cb7c31ec (directives,
  crawl-delay, encoding, cache);
  https://blogs.bing.com/webmaster/May-2012/To-crawl-or-not-to-crawl%2C-that-is-BingBot-s-questi
  (user-agent priority). No current Bing source publishes a robots status/redirect/network table.
- **Live probes (`[observed]` cells)** — `design/sitemap-url-crawler-readings.md`, "Empty-authority
  robots.txt redirect" (Googlebot 2026-12-11, bingbot 2026-12-13): the google cell of
  `redirect_empty_authority` (§3). `design/crawler-fetch-probes.md`: Bing's ten redirects (§3) and the size
  reading (§7). `design/crawler-malformed-rule-probes.md`: malformed lines (§5).
- **Local code** — `src/robots.h:19-25` (non-strict-RFC), `design/PRD.md:74-76,199-206` (matcher
  fidelity/non-goals) + §13 (Amendment A, version scope), `R/fetch-policy.R:88,91,202` (1xx, 206,
  oversized), `R/allowed_by_robots_url.R:176,193` (allowed default `NA`; `missing` → TRUE).
- **Fetch rules (redirect count, size, downgrade, per engine)** —
  `design/engine-fetch-rules-sources.md` (read 2026-11-05). **Safety level** —
  `design/adr/0001-safety-level-vs-engine-ruleset.md`; sitemapr
  `docs/decisions/ADR-003-network-safety-policy.md` (the guard) and `ADR-009` §3 as amended
  (precedence).
