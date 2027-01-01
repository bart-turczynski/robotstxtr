# robotstxtr (development version)

## Breaking changes

* The `ssrf_guard` argument is gone, and so is that column of `$results` and `$evidence`. Passing the argument is an error; `fetch_allow_ranges` lists the internal ranges you allow (#58).

* Every function that fetches still refuses `localhost`, private addresses and names that resolve to them: `ssrf_blocked`, `allowed = NA`. `fetch_allow_ranges = c("127.0.0.0/8", "::1/128")` opens your own machine.

* Fetches never use a proxy. On a machine that reaches the internet only through one, they end as `network_error`.

* `httr2::with_mocked_responses()` no longer reaches the package, which asks the real network instead. Test against a local web server and open its address with `fetch_allow_ranges`.

* `robots_evaluate_text_v1()` and `robots_evaluate_url_v1()` refuse a product token with anything but letters, `_` and `-`, so also `"*"`, `"360Spider"` and `"Googlebot/2.1"`: `NA`, `input_invalid`, where 0.3.1 could give a decision (RFC 9309 §2.2.1).

* The v1 functions remove `/./` and `/../` and a user name from a URL before matching, so answers can change. `url_normalization = "none"` keeps the URL as given (RFC 3986 §5.2.4).

* The v1 `google` ruleset gives `Googlebot-Image` and similar crawlers the `Googlebot` group when they have none of their own, and lets the AdsBot family ignore `User-agent: *`.

* The v1 `yandex` matcher now matches the rule `/a` to the URL `/%61`, but no URL to a rule with a lower-case escape, an escape such as `%7E`, or raw non-ASCII letters.

* The v1 `yandex` and `bing` matchers follow group names, blank lines and misspelled lines as the engines' own testers do, so answers can change.

* The v1 `yandex` ruleset allows everything when a fetched file is over 512,000 bytes; a smaller one is read.

* The v1 `bing` matcher reads a file's first 512,000 bytes, up to the last complete line. Bing documents no limit; Bingbot was seen to stop between 500,100 and 512,000 (#238).

* The v1 `google` ruleset reads a 429 like a 5xx: `context_required` (#139).

* `allowed_by_robots_url()` and the v1 `google` matcher read a file's first 512,000 bytes, not 524,288, up to the last complete line.

* A 2xx file over `max_bytes` is read up to its last complete line, with `body_truncated = TRUE`; it was `body_too_large` (RFC 9309 §2.5).

* A URL that a browser and the matcher would read as two different hosts is refused as invalid input, and so is one without a host, such as `https:///example.com/`.

* A redirect to an address with a user name in it is refused as `ssrf_blocked`. One with an unusual 3xx status, several `Location` fields or no host in them is a `redirect_error`.

* A server that never answers the TLS handshake ends as `timeout` after about 3 seconds, not as `network_error` after 10. `connect_timeout` sets the limit.

* `timeout` is one budget per site, redirects included, rounded up to whole seconds.

* A robots.txt packed in anything but one whole layer of `gzip`, such as `br`, is a `network_error` when the status is 2xx (#110).

* A 404 whose body can't be unpacked keeps its status and counts as a missing file; it could be a `network_error`.

* The validator has about 100 new checks, so a file that was `valid` can now get `warning`, such as one with `Disallow: /` under `User-agent: *`, which ChatGPT does not obey.

* The validator gives an empty `Disallow:` the info `allow_all_disallow`, not the warning `empty_rule_value`. A file without rules is `valid` with the info `no_rules`, not an error with `missing_user_agent`.

* `robots_validate_url()` has a code for each kind of failed fetch and redirect instead of `acquisition_failed`. A 403 or another 4xx is a warning, not an error.

* The validator sums up a code found on more than ten lines in one row. `per_line = TRUE` gives every row.

* Results take no row names from a named `url`: `results["home", "allowed"]` is now `NA`. Select a row by `input_id`, the position of its URL (#143).

* Take columns by name, not by number: `body` in `$robots` moved from 14 to 32, and `matched_rule_value_raw` in v1 results from 34 to 47.

* `rbind()` of a `$robots` table saved by 0.3.1 with a new one fails, since the new one has 18 more columns.

* `robots_body()` raises `robotstxtr_no_source` for a result without any file; it was `robotstxtr_ambiguous_source` or, with a `source_id`, `robotstxtr_unknown_source` (#147).

* `print()`, `format()` and `str()` show counts, row numbers and status codes, not URLs or user agents. Warnings and errors name a file or URL by its row number (#25).

* `ssrfr (>= 1.1.0)` replaces `httr2` in Imports, `punycoder` is new there, and `rurl (>= 3.1.0)` is required.

## New functions

* `robots_ai_crawlers_v1()` (experimental) reports what a robots.txt says to 39 AI crawler names of 16 companies: named or not, which group applies, and the decision per path (#157).

* `robots_compare_documents()` compares robots.txt files, local or fetched, by bytes, by rules and by what each reader decides. In `pairs`, match `document_id` exactly, numbers with numbers and text with text.

* `robots_compare_fetches()` compares what a site answers to different URLs, user agents and repeated requests, within a limit on requests.

* `robots_inspect_user_agents()` lists every `User-agent` line of a file, how a matcher reads it, and which known crawler it names.

* `robots_validate_full()` runs the thirteen checks that can stop early on a large file without their limit.

* `robots_parse_text()` lists a file's groups, rules, Sitemap lines and `Crawl-delay` values, with line numbers, as Google, Bing or Yandex reads them (#204).

* `robots_origin_key()` gives the address of the robots.txt that governs a URL.

* `robots_capture()` and `robots_capture_data()` keep the full record of a fetch, such as headers and curl's errors. It can hold secrets, so it is off unless you ask.

## New arguments

* `reader` in the v1 functions names a ruleset and matcher in one word: `"google"`, `"bing"`, `"yandex"`, `"rfc9309"`, or the AI user agents `"chatgpt"`, `"claude"` and `"gemini"`.

* `catch_all = TRUE` in the v1 functions asks what a crawler may do when no group names it (#50).

* `url_normalization` in the v1 functions chooses how a URL is read before matching: `"rfc3986"`, `"whatwg"` or `"none"`. `url_steps` (experimental) does so step by step.

* `redirect_limit` (5) and `connect_timeout` (3 seconds) in every function that fetches. A v1 answer never uses a file past the redirects that its engine follows (RFC 9309 §2.3.1.2).

* `safety_level = "crawler"` follows a redirect from `https` to `http`, as public crawlers do; the default, `"strict"`, refuses it.

* `destination_robots = TRUE` also reads the robots.txt of another site that a redirect ended on, and reports it apart.

* `robots_txt` can be a raw vector in `robots_evaluate_text_v1()` and `allowed_by_robots_text()`, so a saved file is read as it was fetched.

* `extra_crawlers` in the validator and in `robots_inspect_user_agents()` adds crawler names of your own.

## Matchers and results

* The `rfc9309` matcher now answers. `rfc9309_basis` says whether RFC 9309 requires, recommends or leaves open each answer.

* The `rfc9309` matcher takes less time on unusual files.

* The `chatgpt` and `claude` readers read `%24` and `%2A` as Google does. In a first live test both fetchers turned them into `$` and `*`, so they can decide otherwise (#246).

* The `yandex` and `bing` matchers are robotstxtyandex 0.6.0 and robotstxtbing 0.5.0, and take any crawler name, not only the engines' own.

* The `yandex` matcher skips a line without a colon between two `User-agent` lines, so the lists before and after it are one group (#203).

* v1 results say whose group decided (`group_token`), how it was chosen (`group_selection`) and on what evidence, and `group_note` names crawlers whose operators say that they ignore robots.txt.

* v1 results hold the URL that was matched (`matcher_url`), and say where the RFC 3986 and WHATWG readings of it are decided differently.

* The v1 `google` ruleset allows everything after a redirect to an address without a host, such as `https:///example.com/robots.txt`, as Googlebot was observed to do.

* The `bing` ruleset allows everything behind more than ten redirects, as Bingbot was observed to do, when `redirect_limit` lets the fetch go that far (#125).

* The `bing` and `yandex` matchers refuse a URL without a scheme (#141).

* The `google` matcher no longer parses a file, or picks a crawler's lines, again for each URL you ask about (#149).

* `robots_evaluate_text_v1()` answers a call with many URLs in less time than 0.3.1 did, when most of them are ordinary `http` or `https` URLs (#168).

* A NUL byte ends its line for the `google` matcher, also in a fetched file, as in Google's open-source parser.

* `as_legacy_robots_decisions_v1()` also takes a result that robotstxtr 0.3.1 saved (#146).

* `robots_resolve_matcher_profile_v1()` returns a row for every valid crawler name. Any other, such as `"*"`, is an error for `bing` and `yandex` only. `token_policy` is `recorded_profiles` for `bing` and `yandex`.

* The contract's schema revision is `2026-12-31.3`; it was `2026-08-25.1`.

## Fetching

* A host name is resolved once, its addresses are checked, and the connection goes to those addresses only.

* `$robots` gains the redirects (`redirect_hops`), why a chain or fetch was stopped, `Content-Type`, `Content-Encoding`, `Retry-After` with its delay, and the cache headers.

* `content_flag` marks a body that looks like HTML, XML, JSON or binary data; it is matched all the same.

* A host with non-ASCII letters is mapped with UTS #46, so `BÜCHER.example` and `bücher.example` share one robots.txt (RFC 3986 §3.2.2).

* A response header may take up to 64 KiB and 256 fields. `fetch_user_agent` must be a valid header value.

* A time limit (`setTimeLimit()`) or Ctrl-C ends a call while a matcher runs (#137).

* Text is read the same in every locale, a C session on Windows and a Turkish one included (#119).

## Validator

* Group checks report crawlers named twice or stacked by accident, and `User-agent: *` rules that a named group does not inherit: `user_agent_repeated_group`, `wildcard_disallows_not_inherited`, `allow_reopens_wildcard_disallow` and others.

* `user_agent_cut`, `user_agent_near_miss` and `user_agent_product_name` report a `User-agent` value that does not name the crawler it seems to mean, such as `Googlebot-Imag` or `Claude`.

* AI crawler checks report a `ChatGPT-User` or `*` group that ChatGPT does not obey, names left out of a company's set, and the draft `__usage_ai-training` token.

* Rule checks report a pattern that matches less, more or nothing: `rule_slash_split`, `rule_end_anchor_query`, `rule_query_parameter_position`, `rule_prefix_sibling`, `rule_star_led_pattern` and others.

* Rule checks report spaces, invisible characters, `#`, `$`, raw non-ASCII letters and percent-escapes that keep a rule from matching.

* `disallow_tied_by_allow`, `duplicate_rule`, `disallow_tied_for_some` and `allow_opens_for_some` report rules that cancel or repeat each other, for all readers or for some.

* `allow_index_opens_folder` says when `Allow: /d/index.html` opens the folder `/d/` for some crawlers only (#207).

* The validator says what to write when one rule lists several paths, names who reads `Crawl-delay`, `Clean-param` and `Host`, and warns less about lines that do no harm (#267).

* The validator tries another page file when a crawler can fetch the first example despite a rule that blocks the file type (#258).

* For groups naming only Yandex crawlers, the validator names the escaped rule when a blocked page file has two spellings (#261).

* `user_agent_repeated_group` is a warning where one group allows a crawler what another blocks, and says who wins.

* `rule_missing_leading_slash` suggests `/private/` for a rule written as `private/`.

* The validator says which readers recognize a rule or `User-agent` line with a misspelled name or a missing colon (#259).

* `accepted_directive_prefix` and its variants report a key such as `DisallowAITraining`, which Google reads as `Disallow`.

* Body checks report HTML, XML, JSON, compressed and UTF-16 files, and one longer than Google or Claude's fetcher reads (`file_over_size_limit`).

* Sitemap checks report a URL that is not absolute, or on an internal host or another site.

* For a `Disallow: /` under `User-agent: *`, the validator names the crawlers that it does not stop. It also names the first rules that Claude-User reads otherwise because of a last `/` (#235).

* `robots_validate_url()` says what Google, Yandex and Bing do with a failed fetch or redirect. It also checks `Content-Type`.

* `Content-Signal` and `License` lines get their own codes: `content_signal_directive` and `rsl_license_directive`.

* A check that would take too long on a large file stops and says so (`rule_check_stopped`).

* The validator runs more checks than in 0.3.1. A file of a few kilobytes can take several tenths of a second to check (#270).

## Documentation

* `?robots_validation_codes` explains every code of the validator, and `?robots_evaluation_details` how the v1 functions reach a decision.

* `?allowed_by_robots_url` lists what each HTTP status gives, and `?robots_evaluate_text_v1` the limits of the Bing matcher.

* `inst/COPYRIGHTS` has the notice of the Unicode data that the validator uses (#150).

# robotstxtr 0.3.1

* `DESCRIPTION` now names Google LLC as copyright holder of the bundled Google matcher, and `inst/COPYRIGHTS` gives the copyright and license of every bundled component.

* The SSRF guard now blocks more spellings of the GCP metadata host: a trailing dot, the bare `metadata`, UTS #46 fullwidth forms, and upper case under `tr_TR` (ROBO-dxrljrde).

* Trailing dots are dropped before every SSRF check, so `169.254.169.254.` and `0x7f000001.` are read, and blocked, as the IPv4 literals they spell (ROBO-dxrljrde).

* `httr2` is now required at `>= 1.2.0`: under 1.1.x a fetch could leave its connection open, read past `max_bytes`, and ignore the mocked transport (SEOR-thlzqzac).

# robotstxtr 0.3.0

* `robots_engine_contract_v1()` and `robots_engine_contract_v2()`, at schema revision `2026-08-25.1`, publish which product tokens each `bounded_profiles` backend accepts, as `supported_profiles` rows (ROBO-qgxekgph).

* The Yandex backend accepts `Yandex` and `YandexAdditionalBot`, not `YandexBot`; Bing accepts `bingbot` and `adidxbot`. `YandexAdditionalBot` and `adidxbot` never fall back to a `User-agent: *` group.

* New `robots_resolve_matcher_profile_v1()` checks a product token against a backend before any fetch, raising `robotstxtr_unresolvable_matcher_profile` with the accepted selectors named (ROBO-nvuwpktu).

* Added `robots_engine_contract_v2()` and the Bing `matcher_backend`, bounded to `bingbot` and `adidxbot`, with four new non-decision statuses; an unofficial profile, not affiliated with Microsoft (ROBO-qetsyvwv).
* The SSRF guard classifies IPv6 unspecified and loopback addresses by value, so `::0.0.0.1` is loopback and `::0.0.0.0` unspecified (ROBO-pzgzxkoj).
* The SSRF guard's IPv6 link-local (`fe80::/10`) and AWS metadata (`fd00:ec2::/32`) rules match by value, so zero-padded spellings such as `fd00:0ec2::254` are blocked (ROBO-pjvypcjk).
* The SSRF guard decodes 6to4, Teredo and ISATAP IPv6 addresses and classifies the IPv4 address each wraps, so `2002:a9fe:a9fe::` is blocked (ROBO-laydgesq).
* An IPv6 literal that does not expand to exactly 8 hextets, such as `fe80:::1`, is refused as `malformed-address` (ROBO-udnyuuwn).
* An IPv6 literal ending in a single `:`, such as `::1:`, is refused as `malformed-address`; no blocked range had been reachable (ROBO-zavqklmi).
* SSRF reason codes: `100.64.0.0/10` is now `shared` (RFC 6598), not `cloud-metadata`, and the rest of `0.0.0.0/8` is `this-network` (RFC 791 §3.2); no verdict changes (ROBO-cjnsrmgd).
* A fetched `robots.txt` with an embedded NUL byte no longer aborts `robots_body()`, `allowed_by_robots_url()` or `robots_evaluate_url_v1()`: NUL bytes are dropped before decoding (ROBO-hcqrzikz).

* The documentation site is now <https://bart-turczynski.gitlab.io/robotstxtr/>, built by GitLab CI, replacing the GitHub Pages site (ROBO-qqwkldzv).

* Package metadata now points at GitLab: `URL:` names <https://gitlab.com/bart-turczynski/robotstxtr> and `BugReports:` the GitLab issue tracker (ROBO-bgcloodt).

* `rurl` is now required at `>= 3.0.1`, the lowest version on CRAN, and installation no longer needs the R-universe staging repository (ROBO-depmsgpz).

# robotstxtr 0.2.0

* Added `robots_validate_text()` and `robots_validate_url()` for machine-readable validation under the `google-parser-compatible` profile, with byte, line, directive, group and encoding diagnostics (ROBO-htvtajbr).

* Added the `robotstxtr.engine-aware/v1` evaluation contract through `robots_evaluate_text_v1()` and `robots_evaluate_url_v1()`; policy, matcher backend, product token, User-Agent and limits are explicit in every result (ROBO-unowhvjx).
* Results carry neutral acquisition evidence and explicit non-decision states; the pinned Google matcher is the first end-to-end backend and applies its 500 KiB prefix limit (ROBO-unowhvjx).
* Added `robots_engine_contract_v1()` for revision and capability negotiation, and `as_legacy_robots_decisions_v1()` as the bridge to the unchanged legacy schema (ROBO-unowhvjx).
* Added the Yandex `matcher_backend`, bounded to profile `yandex-0.1.0` and the crawlers `Yandex` and `YandexAdditionalBot`, with a new `matched_rule_value_raw` column; an unofficial compatibility profile (ROBO-sbyndsws).
* Development installs resolve the pre-CRAN `rurl` dependency chain through the author's R-universe instead of nested GitHub remotes (ROBO-yasmzyhl).

* `robots_fetch()` and `allowed_by_robots_url()` now refuse origins and redirect targets that resolve to private, loopback, link-local or cloud-metadata addresses, reporting `ssrf_blocked` and an `NA` decision (ROBO-quovenef).
* The new `ssrf_guard` argument (default `TRUE`) on `robots_fetch()` and `allowed_by_robots_url()` disables the guard for trusted intranet hosts (ROBO-quovenef).

# robotstxtr 0.1.0

* Initial release.
* Public API: `allowed_by_robots_text()`, `allowed_by_robots_url()`, `robots_fetch()` and `robots_body()`, to evaluate crawl permission and fetch or extract a `robots.txt` body.
