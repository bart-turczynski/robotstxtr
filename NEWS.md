# robotstxtr (development version)

* Validator: new `file_over_size_limit` reports a file longer than Google or Claude's fetcher takes, and the group and rule checks no longer read the lines Google does not (#134).

* Validator: `user_agent_cut` says which matchers obey `User-agent: * (all)` or `bingbot/2.0`, and a misspelled `YandexAdditional` is no longer said to get the `*` group (#133).

* Validator: `wildcard_disallows_not_inherited` and `allow_reopens_wildcard_disallow` name the rules to repeat or remove only where the matchers confirm the result, `*` Allows among them; a group let into a closed site gets an info without advice (#130).

* Validator: no row now says to delete a rule whose loss would join its group to the next: `empty_disallow_with_full_block` says what to write instead, `disallow_tied_by_allow` and `duplicate_rule` say to keep the line (#131).

* Validator: time and memory grow in line with the file where it has many rules with non-ASCII text, many `?q=` rules, or many named groups beside many `*` rules (#132).

* `as_legacy_robots_decisions_v1()` converts a result that robotstxtr 0.3.1 saved; it stopped with an error (#146).

* `inst/COPYRIGHTS` now has the copyright notice and license of the Unicode data that the validator uses (#150).

* Help: `?robots_evaluate_text_v1` names the size limits of the Bing matcher, and `?robots_evaluate_url_v1` says that the `bing` ruleset decides no fetched file and which pair does (#145).

* `robots_compare_fetches()` also compares the redirects (`redirect_hops`: status and target) and `safety_block_reason`. When a server sent two agents to different places and the chain ended there, it said that nothing differed. A timeout no longer counts as another body (#148).

* Printing a result says how to print a table without the stored files, which would show every byte of each; a result with a table taken out can be printed; and `robots_body()` says so when a result holds no file (#147).

* The note on a Yandex robot now says when Yandex lists it as one that does not take the `User-agent: *` rules into account, such as `YandexDirect` (#147).

* A page with twenty or more HTML comments on one line is now recognized as HTML, without a warning (#147).

* A URL, user agent or product token vector with a missing name, or with a string marked `"bytes"`, no longer ends the call with an error: names are ignored and a marked string is read as its bytes. Results no longer take row names from the vector (#143).

* `robots_evaluate_text_v1()`: the Bing and Yandex matchers now refuse every URL without a scheme. One with `://` in its path or query, such as `/go?u=https://b.test/private`, was read as the URL in it (#141).

* A time limit (`setTimeLimit()`) or Ctrl-C now ends a call while a matcher runs. It had to wait until the last URL was done, which a hostile robots.txt could make minutes (#137).

* For a URL that is not valid text, warnings no longer repeat the whole URL (#140).

* The `google` ruleset reads a 429 as it reads a 5xx, `context_required`, as Google's robots.txt page has said since 2 December 2026; it was `not_evaluated`. The validator says so too (#139).

* A fetch that ends at one of our own limits or checks, such as a header that is too long or a `br` body, now has `error_class = "robots_client_limit"`, not `"robots_network_error"`. Under the `google` ruleset such a row and a TLS failure no longer count as documented by Google (#139).

* `robots_evaluate_text_v1()` and `robots_evaluate_url_v1()` now say in `group_note` when a crawler's operator states that it ignores robots.txt, as for `APIs-Google`, `FeedFetcher-Google`, `GoogleDocs` or `Slackbot`, and call the row an `application_choice`; so too for `Applebot`, which follows a `Googlebot` group. `ChatGPT-User`, `Amzn-User` and `Storebot-Google` get a note (#144).

* `APIs-Google` no longer counts as a crawler that ignores only `User-agent: *`: with no group of its own, its row now reads the `*` group as for any other name (#144).

* Under the `bing` ruleset, a robots.txt behind more than ten redirects now allows everything when `redirect_limit` is 10 or more, as Bingbot was observed to do; it was undecided (#125).

* `robots_evaluate_text_v1()` with the `rfc9309` matcher takes the right path from a URL without a scheme that starts with `//` or whose first `/` is in the query, as with Google's: `//a.test/private` is `/private`, and `a.test?next=/private` is `/?next=/private` (#141).

* The `rfc9309` matcher lets an `Allow` or `Disallow` line it can't read (white space inside, no leading `/`, a bad byte) end the list of `User-agent` lines, as every engine's matcher does. With `Disallow: /my folder/` as its only rule, a crawler no longer gets the next crawler's rules. The other reading is the new point `refused_rule` in `rfc9309_basis_points` (#136).

* The `rfc9309` matcher reads a `%` without two hex digits after it as a plain `%`, as every engine's matcher does: `Disallow: /e/%$` no longer blocks `/e/%25`. The other reading is the new point `lone_percent` in `rfc9309_basis_points` (#126).

* The `rfc9309` matcher reads a line again only for a reading that can change it, and compares equal rules once: long files that can be read in several ways are two to four times faster, some hostile ones over ten times, with the same answers (#123).

* The `rfc9309` matcher now stops trying other readings of a hostile file past a limit on its work, and reports the basis `choice` with `closure_limit`; allow and disallow never change (#118).

* A time limit of yours (`setTimeLimit()`) now also ends a call in the steps where robotstxtr catches errors: there it was taken for, say, a URL that cannot be read (#122).

* Validator: new `allow_end_anchor_query` notes an `Allow` such as `/$` beside a `Disallow` for the whole site: it opens `/` but not `/?utm_source=x` (#41).

* Validator: `rule_end_anchor_query` names, for each crawler, the Allow that keeps a query open, not one Allow for all (#112).

* Validator: `rule_render_resource_blocked` no longer drops a line for a Yandex crawler where a second one with other `*` blocks the file too, and says whom such a line serves (#120).

* Validator: the wildcard rows no longer say that a `*` rule below a misspelled `UserAgent: *` line does not apply to Bingbot, whose matcher obeys it (#117).

* Validator: path rows on a group with `User-agent: *` say when they do not hold for Bingbot or Yandex's crawlers, whose matchers can give those another group (#114).

* Validator: path rows ask the readers of Bingbot, AdIdxBot and the AI fetchers too, and name those they do not hold for (#113).

* Validator: a wildcard row no longer says that a group blocks a Yandex crawler by a line that its matcher does not read, such as `Disalow: /` (#113).

* Validator: `user_agent_repeated_group` and `allow_all_disallow` no longer say that a crawler follows a group its own reader passes over (#113).

* New experimental `robots_vendor_coverage_v1()` reports what a robots.txt says to each documented AI crawler name of six companies: named or not, which group applies, and the decision per path (#42).

* Validator: `agent_family_partial` now covers five vendors by the same list, with retired names, and counts a name only where it is the whole `User-agent` value, so not `GPTBot/1.0` (#42).

* A `fetch_user_agent` that holds a line break is now refused with an error.

* `robots_origin_key()`, `robots_evaluate_url_v1()` and `robots_fetch()` read their URLs together, so 50,000 on one site take seconds; a key is `NA` for exactly the URLs refused with `robots_invalid_url` (#121).

* `robots_evaluate_text_v1()` and `robots_evaluate_url_v1()` take `catch_all = TRUE`: what may a crawler do when no group names it? No group for another crawler decides; the schema revision is `2026-12-25.2` (#50).

* A private `robots_capture()` keeps curl's error class and text for each failed attempt, so an expired certificate can be told from one for another host; no result or printed output holds them (#100).

* On Windows in a C session, bytes above 127 in a robots.txt, URL, user agent or file path are no longer read as other characters, which could make a blocked page allowed (#119).

* A URL whose bytes are not valid UTF-8 is now refused in a C session as in a UTF-8 one, with `robots_invalid_url` where it names an origin to fetch (#119).

* `robots_compare_documents()` reads a URL as the same text whatever its encoding mark, so a rule's path no longer adds a second probe beside the same path marked Latin-1 in `urls` (#119).

* The `rfc9309` matcher reads a Latin-1 URL as the other matchers do; a rule for the same non-ASCII text could miss it, which showed a blocked page as allowed (#124).

* The `rfc9309` matcher is several times faster on files with many rules or very long ones, with the same answers (#115).

* The `rfc9309` matcher is much faster on rules with thousands of `*`, and its time no longer grows with the square of a file's length; its answers are the same (#103).

* A robots.txt or redirect packed in anything but one whole layer of `gzip`, such as `deflate` or `br`, is now a `network_error`; a 4xx or 5xx keeps its status (#110).

* Validator: path rows no longer contradict the Yandex matcher for a crawler a file names once, such as `YandexBot` with a blank line before the group's next `User-agent` line (#107).

* Validator: the wildcard rows no longer say that a `*` rule below a misspelled `UserAgent: *` line spares a Yandex crawler, whose matcher gives it that rule (#111).

* Validator: `allow_reopens_wildcard_disallow` names a path and Allow that a Yandex or Bing crawler's own matcher uses, and says "On Google and Yandex" only where both reopen the path (#107).

* Validator: in a very large file, a `rule_check_stopped` row says where `allow_reopens_wildcard_disallow` stopped asking a Yandex or Bing crawler's own matcher (#107).

* Validator: `rule_end_anchor_query` keeps its row where an Allow for another crawler of the group opens the query in a file that names one Yandex crawler by two names (#107).

* Validator: `rule_end_anchor_query` no longer promises that the line it suggests blocks every query: an Allow such as `/x?special` can keep some open (#108).

* A result with no rows now has the column types of one with rows: `source_id`, `error_stage`, `error_class`, `fetch_outcome`, `matched_line` and `body_size` came back as logical (#106).

* Validator: `allow_reopens_wildcard_disallow` no longer says a path is allowed for a Yandex crawler whose own matcher blocks it (#105).

* Validator: `rule_end_anchor_query`, `rule_query_parameter_valueless`, `rule_render_resource_blocked`, `allow_reopens_through_query` and `rule_prefix_sibling` no longer contradict the Yandex matcher where a file names one Yandex crawler by two names (#104).

* Validator: `rule_slash_split` and the wildcard inheritance rows no longer contradict the Yandex matcher where a file names one Yandex crawler by two names in separate groups (#102).

* Validator: `rule_end_anchor_query` leaves out a Disallow such as `/*logged_in=1$`, whose `*` already covers the `?` of the URLs it is for (#46).

* Validator: new warning `allow_opens_for_some` where an Allow some readers skip, such as `Allow /ab` with no colon, opens part of a Disallow for the others; it names a path and both sides (#60).

* Validator: new warning `disallow_tied_for_some` where an Allow with the pattern of a Disallow, such as `Allow /` with no colon, cancels it for some readers only; the row names both sides (#70).

* Validator: `acquisition_redirect_over_budget` now says the fetch stopped before testing the next redirect target, that Google stops at five and reads a 404, and that Bing, observed following ten, may go on (#94).

* Warnings and errors now name a file or document by row number, not URL, host, `source_id` or `document_id`; an ssrfr error's text is in the condition's `detail` field (#83).

* The `ssrf_guard` argument is gone: passing it, even as `TRUE`, is now an unused-argument error; drop positional values too. CRAN's 0.3.1 gave no warning. List the ranges to reopen in `fetch_allow_ranges` instead (#58).

* Evidence, results and `robots_capture()` controls no longer hold `ssrf_guard`; the schema revision is `2026-12-24.1` (#58).

* `robots_evaluate_url_v1()` now checks `fetch_user_agent` before `max_bytes`, as the other fetching functions do, so when both are invalid the user agent error is reported (#58).

* Printing, `format()` and `str()` of result objects now show counts, row numbers and status codes, not URLs, user agents, labels or error text; the tables, serialization and exports still hold them (#25).

* Functions that fetch take `redirect_limit` (default 5) and `connect_timeout` (default 3 seconds) and report the values used; engine results never read a file past the redirects that engine follows (RFC 9309 §2.3.1.2).

* `robots_inspect_user_agents()` reports crawler operators, purposes and coverage and accepts your own crawler table.

* Redirects and sitemaps on sibling subdomains stay on the same site even when rurl requires a URL scheme.

* The validator now reports when Bing cannot group stacked User-agent lines because the file exceeds a parser limit, and then no longer advises deleting a line.

* Validator: `user_agent_cut` no longer reports a User-agent line that ends past the 512,000 bytes Google reads (#98).

* Validator: a value holding a second directive no longer gets a row saying how Google reads it when its line ends past the 512,000 bytes Google reads (#85).

* Validator: `invalid_utf8` on an Allow or Disallow value now names the percent-escaped value Google's matcher reads and says the package's Bing, Yandex and RFC 9309 matchers do not match it (ROBO-xgxmsukr).

* Validator: new `sitemap_escaped_whitespace` notes a Sitemap URL whose path holds an escaped space or other whitespace (`%20`, `%09` to `%0D`): valid, but unusual (ROBO-qjaqgkzi).

* Validator: new `rule_wildcard_length_split` warns when an Allow and a Disallow decide a path one way on Google and Bing and the other on Yandex, which counts no `*` or final `$` in rule length (ROBO-uhmkmzfw).

* Validator: new `bing_rule_raw_non_ascii` warns that a rule with a raw character above U+00FF, such as `ж`, misses the percent-encoded URL for Bingbot and AdIdxBot, as Bing's tester measured, though Google blocks it (ROBO-fridzewo).

* Validator: `bing_rule_inert_unicode` no longer fires on rules in groups Bingbot and AdIdxBot never select, or before any User-agent (#62).

* Bing and Yandex warnings now ask you to check the intended URL before percent-encoding potentially stray characters.

* `robots_fetch()` can retain sensitive evidence from the same requests with `robots_capture()`, using the pinned ssrfr 1.1.0 build (ROBO-rmbyiizm).

* Validator: a `rule_without_user_agent` row after an empty User-agent line now names, per reader, the group that takes the rule or that none does, and the lines to fix (ROBO-zrgjedli).

* The validator now reports `rule_without_user_agent` when an empty User-agent leaves a rule outside any group for Yandex even though Google keeps it.

* A robots.txt redirect to `https:///host/x` or `///host/x`, an empty authority, is no longer followed; Google reads it as allow-all, and the validator reports `acquisition_redirect_empty_authority` (ROBO-mqsxyqkl).

* Validator: `accepted_directive_prefix_live` advises an empty `Allow:` also where the group's other rules lack a colon and the package's Bing matcher ignores them (ROBO-gudcxwpk).

* The `bing` backend obeys listed misspelled names for `bingbot` and `adidxbot`, such as `Disalow`, `Allowed` and `DisallowAITraining`, as Bing Webmaster Tools' tester did on two dates; validator rows follow (#86).

* The `bing` backend obeys some lines with no colon for `bingbot` and `adidxbot`, such as `Disallow /x` and `Allow /x`, so such files can change their answer; other tokens still ignore them (#86).

* `robots_compare_documents()` shows and counts Bing's rules per reading in `tokens`: `reader_view` `bing`, `bing_adidxbot` or `bing_other`; change tables gain `from_reader_view` and `to_reader_view` (#96).

* `YandexAdditionalBot` also follows groups named `YandexAdditional` or `YandexAdditionalBot/1.0`, the latter first, so answers can change both ways: `ranked_names_only`, schema revision `2026-12-25.1` (#93).

* Validator: new `user_agent_product_name` notes that `User-agent: Claude` is a product name and the crawler is called `ClaudeBot` (#55).

* Validator: new `user_agent_near_miss` reports a misspelled crawler name such as `Googlebot-Imag`; `extra_crawlers` adds names of your own (ROBO-zinrdljp).

* Validator: `duplicate_rule` and `disallow_tied_by_allow` no longer count a line that the package's Bing, Yandex or RFC 9309 matcher ignores, such as `disallow /x`, against one it applies (ROBO-vdjtxkzx).

* Validator: Disallow-type prefix keys split out of `accepted_directive_prefix`, so its counts change, into `accepted_directive_prefix_live`, `_canceled` and `_redundant` (info), which replace their tie, duplicate and twin rows (ROBO-xdzgtkmm).

* Validator: rows that call a line idle or groups merged now hold in Bing's, Yandex's and the RFC 9309 matcher's own groups, not only Google's (ROBO-krwiccrm).

* Validator: an HTML body is now `"warning"`, not `"error"`, and reports only lines a reader acts on (`html_body_active_line`); test for `html_body`, or pass `per_line = TRUE` for every row (ROBO-xwldycai).

* The validator gives one summary row for a code with over ten rows of one severity; callers counting rows per code pass `per_line = TRUE` (ROBO-nvifltak).

* Validator: `user_agent_repeated_group` and `user_agent_duplicate_in_group` ignore a User-agent on line 1 behind a byte-order mark, which Bing does not read (ROBO-dmoucgpb).
* Validation warns when a valid UTF-8 rule holds raw non-ASCII characters, which the Yandex backend matches to no URL (ROBO-ovgfyowt).

* Validation warns when valid UTF-8 rules contain characters in the Bing backend's Tester-based inert set (ROBO-wrlaufai).

* `fetch_allow_ranges` preserves metadata-endpoint errors with ssrfr 1.1.0 and rejects zero-padded exact endpoint ranges (ROBO-yecdcaqx).

* `robots_compare_documents()` fills Yandex's rules, groups, other lines and `selected_group_lines` from the Yandex library's own parse inventory (ROBO-yvcpayax).
* New `robots_inspect_user_agents()` preserves declaration bytes, separates RFC syntax from backend interpretation, and reports auditable spelling views and counts (ROBO-lfxjkycf).

* AI readers model the seven HTTP failure codes observed on 2026-12-07; evidence notes distinguish measured URL and size behavior from intentional divergences (ROBO-plbstvvt).
* Validator: `nocache` is an unsupported robots.txt directive; repeated wildcard groups explicitly exclude Claude-User on invalid UTF-8 bodies (ROBO-plbstvvt).

* New `gemini` reader: Gemini's user fetcher, GoogleAgent-URLContext, obeys a `Google-Extended` group, else `*` (2026-11-20 to 2026-12-10 probes); schema revision stays `2026-12-07.1` (ROBO-vawdllds).
* `chatgpt` reader: `readers$behaviors` records an HTML-served robots.txt, a same-site cross-host redirect and the refusal onset after an OAI-SearchBot read (2026-11-29 to 2026-12-09 probes) (ROBO-ztdpzujc).
* URLs with a non-ASCII host, such as `https://bücher.example/`, stay valid input with rurl versions after 3.1.0 (RFC 3986 §2.5) (ROBO-srbvuidu).
* `robots_compare_documents()` no longer aborts when deriving probes from a rule value of 5,000 bytes or more (ROBO-kjkxxote).
* Validator: `rule_slash_split` no longer says it holds for Claude-User, and its `Allow` rows say what Claude-User does instead (ROBO-sixcrrvz).
* `robots_compare_documents()` fills Bing's rules, groups, other lines and `selected_group_lines` from its core's own parse inventory (ROBO-clmquwuo).
* The `bing` and `yandex` backends decide any RFC 9309 identifier token, unrecorded ones `exact_else_wildcard` as `project_behavior`, filling `group_token`; `robots_resolve_matcher_profile_v1()` returns their row with `group_selection_provenance` and `note`, else aborts `robots_invalid_product_token` (ROBO-bqfdoimn).
* `token_policy` reads `recorded_profiles`, not `bounded_profiles`, for `bing` and `yandex` in `matcher_capability` and `robots_resolve_matcher_profile_v1()` (ROBO-bqfdoimn).
* `claude` reader: Claude-User's own group over `*`, and no group beside only a sibling Anthropic or OAI-SearchBot group, are `observed` (2026-12-07 probes) (ROBO-gcurzngy).
* `claude` reader: each invalid UTF-8 sequence in robots.txt reads as U+FFFD before matching, as Claude-User did (2026-12-07 and 2026-12-08 probes); the size limit still counts served bytes (ROBO-gjhhpmaf).
* `robots_validate_text()` drops its Claude-User statements (wildcard inheritance, `query_slash_encoded`, the `rule_slash_split` sentence) on a body that is not valid UTF-8 (ROBO-gjhhpmaf).
* `chatgpt` reader: an OAI-SearchBot group beside a separate ChatGPT-User group, and no group beside only `ChatGPT`, `OpenAI` or `OAI` groups, are `observed`; `wildcard_group_not_obeyed` agrees (ROBO-ljqhrlgx).
* The `bing` backend is now robotstxtbing 0.5.0 and the `yandex` backend robotstxtyandex 0.5.0 (profile `yandex-0.3.0`); `matcher_revision` names the new pins (ROBO-jtsmzesl).
* The `bing` backend ends a stacked `User-agent` run at a line without a colon such as `Foo bar` or `Crawl-delay 5`, but not at a single word (#76).
* The `yandex` backend reads `YandexBot`, with `Yandex` as its alias, selecting the group naming the longest prefix of `YandexBot/3.0`: `group_selection` `prefix_else_wildcard` (ROBO-hegmdbon).
* The `bing` backend reads `bingbot/2.0`, `bingbot 2.0` and `bingbot*` groups as bingbot's: `group_selection` `exact_or_suffix_else_wildcard` (ROBO-mtjcdmjm).
* The `bing` backend reads a name with a dot or a digit after it, such as `bingbot2` or `adidxbot.x`, as that crawler's; `adidxbot` now has `group_selection` `exact_or_suffix_only` (#127).
* The `bing` backend ignores a rule that holds `€`, `’` or `Đ`, and the validator's `bing_rule_inert_unicode` reports it (#127).
* The `bing` backend keeps less in memory while it reads a file (#129).
* The `bing` and `yandex` backends end a line at a bare CR, so CR CR LF is two line ends (RFC 9309 §2.2) (ROBO-gwmdrbrv).
* The `yandex` backend skips a leading byte-order mark (ROBO-kuxdvvpi).
* The `yandex` backend trims spaces and tabs before a directive's colon (ROBO-ofsrftdt).
* The `yandex` backend ends a stacked `User-agent` run at any other line, blank and comment lines included (ROBO-akmpmvht).
* The `yandex` backend skips an empty `User-agent` value inside a stack and keeps the group (ROBO-xpzkfjbj).
* The `yandex` backend upper-cases the target's escapes, so a rule with a lower-case escape never matches (ROBO-polznjqh).
* Raw non-ASCII rules stop matching: the `yandex` backend escapes the target's non-ASCII bytes, and `bing` ignores rules with Latin-1 characters or listed combining marks (ROBO-spssfbdo).
* Validator: `query_slash_encoded` names a `Disallow` that already matches the same URLs (ROBO-gsidvwio).
* Validator: new `query_slash_encoded` warning on a `Disallow` whose query holds `/`, which Claude-User checks as `%2F` (ROBO-zhoqyxnx).
* Validator: new `named_group_not_obeyed`, `wildcard_group_not_obeyed` and `agent_family_partial` for AI crawler groups; `user_agent_cut` warns on `ClaudeBot/1.0`, `rule_slash_split` on a Claude-User trailing `/` (ROBO-frmysrfv).
* New `robots_compare_documents()` compares robots.txt files, local or fetched under a budget, by bytes, rules and per-reader decisions (ROBO-wkxsizby).
* The `rfc9309` reader and matcher backend now decide every row they match, with new `rfc9309_basis` and `rfc9309_basis_points` columns saying whether RFC 9309 requires, recommends or leaves each answer open (ROBO-tcgppljp).
* `robots_fetch()` and URL evaluation (but not `url_normalization = "whatwg"`) refuse an empty host, `https:///example.com/` (RFC 9110 §4.2.1); Sitemap checks newly refuse `https://\s.xml` and raw blanks or controls (ROBO-ujuviczh).
* `robots_fetch()`, `allowed_by_robots_url()`, the v1 facades and Sitemap checks read URLs by the WHATWG URL Standard; in Sitemap checks and the redirect log `\` ends the host; requires rurl >= 3.1.0 (ROBO-bbnrfsky).
* Origin keys refuse a URL holding a raw `\` before the query, a tab or newline, a `;` in the authority, or an authority RFC 3986 reads differently, as invalid input (ROBO-bbnrfsky).
* Origin keys and Sitemap checks read a numeric IPv4 host (`127.1`, `0x7f.1`, `2130706433`) as its address (`sitemap_internal_host`) and refuse `foo.0x10` and `exa|mple.com` (ROBO-bbnrfsky).
* A space in an origin URL's path is escaped as `%20`, not refused; an IPv4-mapped host keys as `[::ffff:7f00:1]` (ROBO-bbnrfsky).
* With rurl 3.1.0 on R < 4.2, a bracketed IPv6 origin key carries zero-padded pieces (`[0064:ff9b::…]`) until the next rurl release (ROBO-bbnrfsky).
* Validator: `allow_reopens_through_query` is now a warning, and also reports an Allow that a cut User-agent value such as `bot*` joins to the crawlers of a Disallow (ROBO-vuippbam).
* Validator: `user_agent_cut` names a browser-style value such as `Mozilla/5.0 (compatible; Googlebot/2.1)` and the crawler token it likely meant; a warning when that Google crawler misses the group (ROBO-cycexjvg).
* v1 facades: `disagreement_clients` names the surveyed clients, per path and query, when raw non-ASCII bytes escaped upper case alone separate the two forms; literal dot segments stay neutral (ROBO-omdhzehf).
* Validator: `rule_end_anchor_query` now names the line that closes the gap (`Disallow: /x?` for `/x$`) and also reports `/x?$`, which blocks only the empty query (RFC 9309 §2.2.3) (ROBO-yhkaugan).
* v1 facades: experimental `url_steps` replaces a reader's URL steps; `escape_high_bytes` reads raw non-ASCII paths as Google's escaped rules (ROBO-kcyfplaz).
* Validator: `byte_order_mark` now says Bing Webmaster Tools' tester read the mark as part of line 1, and what that tester lost there (ROBO-wjdzqtcu).
* Validator: `accepted_directive_prefix` on a key like `DisallowAITraining` now says whether Google applies the line or an identical Allow or earlier Disallow leaves it dormant (ROBO-xekipkgh).
* Validator: new `sitemap_internal_host` warning for a Sitemap URL on a single-label host, `localhost` or an IPv4 literal (ROBO-wcsehuey).
* `robots_validate_url()`: new `sitemap_cross_site` info note for a Sitemap URL on another registrable domain than the robots.txt URL requested (ROBO-xhoqzawz).
* `chatgpt` reader: ChatGPT-User's group note and `measured` dates add the 2026-12-02 re-probe, which found `*` still not binding it (ROBO-kmhnnvuf).
* Validator: stacked and joined `User-agent` warnings follow the package's Bing matcher; colon-less field lines are untested, save `Crawl-delay 5`, where Bing's tester ended a run once; a line-1 byte-order mark hides `User-agent` (ROBO-gkwhuxhz).
* Validator: `user_agent_joined_across_directive` offers moving a line out only when that joins the whole group, and names no engine for a crawler an earlier break cuts off (ROBO-byybbdct).
* Validator: look-alike notes say "first at byte N" for a repeated character; `accepted_directive_prefix` cuts a key past 64 bytes, never inside a character or escape (ROBO-tduiyzhi).
* Validator: stacked-run warnings call most lines Bing finds malformed untested, end the group at a `User-agent` typo; joined warnings never suggest deleting named crawlers or an empty `Disallow:` for a twice-named one (ROBO-ndiuemji).
* Validator: `ai_training_token_stacked` and `user_agent_joined_across_directive` say Yandex ends a stacked group at a blank, comment, `Sitemap`, `Host`, `Clean-param`, unknown or misspelled `User-agent` line, and call a line with no colon untested (ROBO-qezwufjc).
* Validator: `allow_reopens_through_query` no longer stops early on shared, cut-name or many-crawler groups when the crawlers' own rules cannot match the witness URL (ROBO-hrlvneaw).
* Validator: new `robots_validate_full()` runs the seven checks that can stop at their work limit with none, and each `rule_check_stopped` message now names it (ROBO-zaefexrc).
* `robots_fetch()` and `allowed_by_robots_url()` map a non-ASCII host with UTS #46 before punycode, so `BÜCHER.example` shares `bücher.example`'s robots.txt; new Imports `punycoder` (RFC 3986 §3.2.2) (ROBO-lpsmbnmp).
* A non-ASCII host that UTS #46 rejects, or that maps to a URL delimiter such as fullwidth `／`, is now invalid input (ROBO-lpsmbnmp).
* The `bing` and `yandex` backends read an unmarked UTF-8 URL as its bytes under `LC_ALL=C`, as in a UTF-8 locale (ROBO-eaeawkwc).
* `reader = "claude"` and `"chatgpt"`: a Claude-User or ChatGPT-User row whose deciding group case was never probed has `group_selection_provenance` `"inferred"`, not `"observed"`, with a note (ROBO-wnctbqcu).
* `robots_evaluate_text_v1()` and `allowed_by_robots_text()` take `robots_txt` as a raw vector too, so a saved body, NUL bytes included, is parsed as when fetched (ROBO-fgapczut).
* `robots_evaluate_text_v1()` and `robots_evaluate_url_v1()` take `reader`, which replaces the unreleased `preset`, names the parser and policy cells, and takes any product token; five result columns report the group selection (ROBO-bqfdoimn).
* `reader = "chatgpt"` or `"claude"` reads as that agent: its recorded group selection and URL steps, each labeled observed or inferred, on the google backend; unmeasured behavior is not guessed (ROBO-uyfryhlz).
* `reader = "claude"` disallows every URL when robots.txt is over 500,000 bytes, as Claude's API refuses the host, with a warning and `policy_note` (ROBO-osdvlmma).
* v1 `bing` and `yandex` backends refuse a `robots_product_token` outside the identifier grammar as input, before any fetch, as `google` does (RFC 9309 §2.2.1) (ROBO-bqfdoimn).
* v1 `yandex` ruleset: a fetched 200 robots.txt of 500,001 to 512,000 bytes now evaluates its rules; larger is `allow_all`, reason renamed `yandex_file_over_512000_bytes`, `policy_body_limit_bytes` 512000 (ROBO-wjgpdpcv).
* Validator: new `rule_trailing_invisible_character` warning for a rule ending in an invisible or non-ASCII space character; User-agent rows name Unicode format and separator characters too (ROBO-uphlyomt).
* Validator: `rule_prefix_sibling` no longer advises `P$` together with `P/`; it says only what `P` matches (ROBO-dkkbwzur).
* Validator: new `rule_star_led_pattern` info, once per file, for Allow or Disallow patterns led by `*`, outside RFC 9309's path-pattern grammar (RFC 9309 §2.2) (ROBO-ktmnbirm).
* Validator: new `rule_query_parameter_valueless` info for a Disallow like `/*?s=`, which blocks `/x?s=1` but not `/x?s` (RFC 9309 §2.2.2); `rule_check_stopped` covers it too (ROBO-aswiwvuu).
* Validator: the `body_truncated` row of a body cut at `max_bytes` names, in plain words, each check not run on it, and no longer says its lines were validated (ROBO-mgwiemtw).
* `robots_validate_text()` takes time linear in the number of distinct crawlers on wildcard and empty-`Disallow` checks (ROBO-hmpzayxr).
* `robots_validate_text()`'s `rule_query_parameter_position` check no longer slows quadratically on a group naming many crawlers, unless its rules' twins sit in distinct sets of other groups naming as many (ROBO-jblqcvra).
* `robots_validate_text()` checks many `Sitemap` lines faster: one URL parse per file (ROBO-qjynmmzw).
* Validator: `invalid_sitemap_url` also flags a Sitemap URL with an empty host, such as `https:///s.xml` (RFC 9110 §4.2.1, §4.2.2; RFC 1738 §3.2 for ftp) (ROBO-lrzrdsrx).
* Validator: `accepted_directive_prefix` also flags a key Google reads as User-agent by prefix (`User-agents: *`); prefix rows no longer say Bing and Yandex ignore the key (ROBO-lgoehhhq).
* Validator: `accepted_directive_prefix` names a look-alike, invisible or space character in an Allow, Disallow or User-agent key Google reads by prefix (not an accepted typo), by code point and byte (ROBO-xcmvvlkr).
* Validator: `user_agent_cut` and `unknown_directive` name a non-ASCII or zero-width space in a User-agent value or before a key and say what Google reads; a cut `*`-led value says it is not `*` (ROBO-jsecjjyo).
* Validator: new `directive_in_value` warning for a value holding a second directive (`User-agent: * Disallow: /private/`, `ExampleBotAllow: /`), naming the rule Google loses (ROBO-bkzqgvai).
* Validator: `unknown_directive` on a near miss of `User-agent`, `Allow` or `Disallow` (`User-agnet`, `Disaloow`, `Deny`) names that directive and, for User-agent, which group Google gives the rules after it (ROBO-klmjfsvd).
* Validator: new `user_agent_groups_same_rules` info for separate groups, written in plain User-agent, Allow and Disallow lines, with the same rules, whose User-agent lines could share one group (RFC 9309 §2.2.1) (ROBO-rdxgnqhw).
* Validator: new `rule_prefix_sibling` info for `Disallow: /feed` beside `Disallow: /feeds` for the same crawlers: `/feed` already matches `/feeds` (RFC 9309 §2.2.2) (ROBO-otomgbge).
* Validator: new `compressed_body` error for a gzip, zlib or zstd body, which is no longer read as rules; fetch rows gain `content_encoding`, the raw `Content-Encoding` (ROBO-rozvglkd).
* Validator: new `rule_query_crawl_not_index` info, once per file, for Disallows holding `?`, `=` or `&`: robots.txt controls crawling, not indexing (ROBO-jnnnkyat).
* Validator: new `rule_render_resource_blocked` info for a Disallow like `/*.js` or `/assets/*.css` that blocks every script, style or data file of a type a page may load; `rule_check_stopped` covers it too (ROBO-dwywkpes).
* Validator: new `allow_reopens_through_query` info for an Allow like `*/x/`, which also allows `/c?q=/x/` while a Disallow blocks `/c`; `rule_check_stopped` covers it too (ROBO-micbpqbc).
* Validator: new `rule_end_anchor_query` info for a Disallow like `/x/edit$`, which blocks `/x/edit` but not `/x/edit?x=1` (RFC 9309 §2.2.3); `rule_check_stopped` covers it too (ROBO-nzcvlsvk).
* Validator: new `rule_slash_pair` and `rule_slash_split` info codes for a `/x` and `/x/` rule pair or decision split (RFC 9309 §2.2.2); `rule_check_stopped` notes a large file checked only in part (ROBO-roypaoox).
* Validator: new `rule_query_parameter_position` info for a rule like `/*?sort=`, which may miss URLs where `sort` follows another parameter; silent beside `/*&sort=` (ROBO-fuhcwaom).
* Validator: `rule_missing_leading_slash` on a full-URL rule value names the path and query to write instead (ROBO-jdnluzbb).
* Validator: a full-URL rule value with a non-ASCII host or userinfo now also names its origin when it differs from the robots.txt origin, in punycode (ROBO-fswyelia).
* Validator: new `rule_invalid_percent_escape` warning for a rule `%` that starts no two-hex-digit escape, such as an unfilled `%name%` placeholder; a literal `%` is written `%25` (RFC 3986 §2.1) (ROBO-rswdwrnp).
* Validator: new `rule_unencoded_character` warning for a rule holding a raw `{`, `}` or `|`, which RFC 3986 §2 bars from a URI; unfilled `{{name}}` and `*|NAME|*` placeholders are named (ROBO-areyzfoy).
* Validator: new `rule_dot_segment` warning for an Allow or Disallow pattern with a `.` or `..` path segment, which many URL parsers remove before requesting (RFC 3986 §5.2.4) (ROBO-rnjfbhvn).

* Validator: `user_agent_cut` and `unknown_directive` name a look-alike character (a Unicode hyphen, Cyrillic or Greek letter) by code point and give its ASCII spelling; such a `user_agent_cut` row warns (ROBO-wtixhwlo).

* `robots_evaluate_text_v1()` and `robots_evaluate_url_v1()` refuse a `robots_product_token` outside `[A-Za-z_-]` on the `google` and `rfc9309` backends, before any fetch, instead of reading `User-agent: *` (RFC 9309 §2.2.1) (ROBO-mtmkpwuf).

* Validator: wildcard, joined-group, empty-Disallow and stacked-token rows naming a User-agent value Google's matcher cuts add a sentence pointing to its `user_agent_cut` row (ROBO-zqyqbudf).

* Fetch: `robots_fetch()`, `robots_validate_url()` and `allowed_by_robots_url()` take `destination_robots = FALSE`; `TRUE` also reads a cross-site redirect destination's own robots.txt, reported apart, never applied to the origin (ROBO-ybhwztid).

* Validator: a `duplicate_rule` row that repeats a rule only because Google's matcher cuts two User-agent values to one token says so and names the values (ROBO-qwfoyouo).

* Fetch: new `robots_compare_fetches(variants, max_requests)` compares robots.txt responses across chosen URLs, User-Agent headers and repeats under a hard request budget (ROBO-syoccfej).

* Validator: a `License:` line gets `rsl_license_directive` (info; warning unless an absolute URI) stating its scope, and counts in `unsupported_directives`, no longer `unknown_directives` (RSL 1.0 §4.4) (ROBO-ahqpndzq).

* `robots_evaluate_text_v1()` and `robots_evaluate_url_v1()` now remove dot segments (RFC 3986 §5.2.4) and userinfo before matching, adding `matcher_url` and `url_preprocessing_note`; `url_normalization = "none"` keeps the old reading (ROBO-bnvdmdjr).

* Validator: `robots_validate_text()` and `robots_validate_url()` note a User-agent line that repeats a name in its own group, ignoring case, as info `user_agent_duplicate_in_group` (RFC 9309 §2.2.1) (ROBO-wnuttuit).

* `robots_evaluate_text_v1()` and `robots_evaluate_url_v1()` accept `url_normalization = "whatwg"` and flag rows whose RFC 3986 and WHATWG forms decide differently, naming the clients on each side (ROBO-bnvdmdjr).

* Fetch: `robots` rows keep the final response's raw `Cache-Control`, `Age`, `Date`, `Expires`, `ETag`, `Last-Modified` and `Vary` as character columns; `NA` absent, `""` empty (ROBO-zleohwyz).

* Validator: `robots_validate_text()` and `robots_validate_url()` warn `xml_body` or `json_body` when a body starts with markup or looks like JSON, its lines still read as directives (ROBO-mgtngbpm).

* Validator: new `allow_reopens_wildcard_disallow` (warning; info for `Allow: /` grants) when a named group's Allow reopens a path `User-agent: *` disallows (RFC 9309 §2.2.1) (ROBO-cufxicmz).

* Validator: new `wildcard_disallows_not_inherited` (warning; info for `Allow: /` grants) when a named group drops `User-agent: *` Disallows that block a path the group allows (RFC 9309 §2.2.1) (ROBO-pbwijkdq).

* Validator: `wildcard_rules_not_inherited` rows with the same lost rules merge into one row naming each group.

* Validator: `user_agent_cut` states the effect of the cut and is info unless a Google crawler reads a cut token the value did not mean (`Googlebot Image`); other codes name agents as written (ROBO-txnzyugl).

* Validator: a lower-case escape rule whose group already has the upper-case form (Shopify's `%2b` beside `%2B`) is the info `rule_lowercase_escape_twin`, not a `rule_lowercase_escape` warning (ROBO-nvzzjubl).

* Validator: an empty `Disallow:`, the allow-all idiom, is no longer a warning but the info code `allow_all_disallow` (RFC 9309 §2.2) (ROBO-vyystald).

* Suggests `testthat (>= 3.3.0)`: the tests use `local_mocked_s3_method()` (ROBO-obxdzade).

* Validator: `robots_validate_text()` and `robots_validate_url()` add info rows for U+FFFD, invisible characters and possible mojibake in Allow and Disallow values (ROBO-qxcwxtbm).

* Validator: `robots_validate_url()` warns on the Content-Type of a fetched robots.txt: `content_type_malformed`, `content_type_not_text_plain`, `content_type_charset_unsupported`, and `content_type_charset_conflict` for `us-ascii` over non-ASCII bytes; a missing header adds nothing (ROBO-plkpmoll).

* Validator: raw and fetched bodies in UTF-16 or UTF-32, by byte-order mark or byte pattern, warn `utf16_or_utf32_encoding` and fill the new `encoding_signature` columns; `encoding` still means UTF-8 validity (RFC 9309 §2.3) (ROBO-cvpkzckn).

* Validator: `robots_validate_text()` and `robots_validate_url()` warn `rule_control_character` when an Allow or Disallow pattern holds an ASCII control byte, which RFC 9309 excludes from paths (ROBO-rrzsktxc).

* Validator: `robots_validate_text()` notes a crawler named again in a later group (`user_agent_repeated_group`) and warns `empty_disallow_with_full_block`, which Google and Bing block and Yandex allows (ROBO-vnhirero).

* Validator: `robots_validate_text()` warns `user_agent_joined_across_directive` when a Sitemap, Crawl-delay or other directive joins User-agent lines into one group, and notes blank-line joins as `user_agent_joined_across_blank` (ROBO-xepnhfgs).

* `robots_validate_text()` and `robots_validate_url()` now read a NUL-bearing line as Google does: the group checks run, a NUL cutting a rule warns `rule_cut_by_nul`, and NUL-split UTF-8 is `invalid_utf8` (ROBO-xuusttbp).

* On the v1 `google` ruleset, Googlebot-Image and other Google crawlers without a group fall back to their parent token's group, the AdsBot family ignores `*`, and results gain `group_token`; schema revision `2026-11-12.1` (ROBO-fbbmvbob).

* `allowed_by_robots_url()` now reads 512,000 bytes by default (Google's 500 KiB window, not 524,288), up to the last complete line; only responses over 512,000 bytes are affected (ROBO-uwveumyp).

* Under `safety_level = "crawler"`, `robots_validate_url()` reads a refused internal address as an unreachable file, with each engine's reading, not as having no engine reading (ROBO-akfbbake).

* On the Google backend a NUL byte in a fetched robots.txt now ends its line, as in Google's open-source parser, instead of being removed (ROBO-pvqrfvol).

* `robots_validate_text()` and `robots_validate_url()` list only the lost `User-agent: *` Allow rules, which may be exceptions, in `wildcard_rules_not_inherited` when the merged named groups disallow `/` and hold no non-empty `Allow` (ROBO-bwpacxtq).

* Under `safety_level = "crawler"`, a refused 6to4, Teredo or ISATAP address is now `evidence_status = "safety_refused"`, not `"unreachable_local"`: the refusal does not show the target is internal (ROBO-aoslfvnx).

* New `fetch_allow_ranges` argument on the four fetching entry points: the CIDR ranges listed are fetched at either safety level, in place of `ssrf_guard = FALSE`; cloud-metadata endpoints stay refused (ROBO-bamcjvwn).

* `robots_validate_url()` notes an `https` to `http` redirect followed under `safety_level = "crawler"` as `redirect_downgrade_followed`; legacy `robots` frames gain a `redirect_hops` column (ROBO-cscdbael).

* `robots_fetch()`'s `content_flag` and `html_body` warning no longer read SVG, RSS or Atom roots, or a comment-led robots.txt, as HTML unless an `<!doctype html` or a line opens with `<html`, `<head` or `<body` (ROBO-isbpzgqn).

* Under `safety_level = "crawler"`, a refused internal address is now `evidence_status = "unreachable_local"`, which no ruleset reads as allow or deny; schema revision `2026-11-11.1` (ROBO-jqwukcog).

* `safety_level = "crawler"` is now available: it follows an `https` to `http` redirect as an ordinary hop, and needs ssrfr 1.0.0.9001 (ROBO-lwdxzdhw).

* `robots_fetch()`'s `content_flag` and the `html_body` warning now catch an HTML page opening with inline script or style, or cut at `max_bytes` on its first line (ROBO-qquftxcx).

* `robots_validate_text()` now warns `rules_after_nul_removal` when NUL bytes hide rules, even beside other rules (ROBO-ctdkqawi).

* `robots_validate_text()` and `robots_validate_url()` now take time linear in the number of diagnostics (ROBO-dbvmxcfw).

* The v1 `google` matcher parses each distinct robots.txt once per call, not once per URL (ROBO-iooslxvj).

* `robots_validate_text()` recognizes the draft aipref `__usage_ai-training` token: an info, warnings on near misses, unusable lines and stacked groups, and no `wildcard_rules_not_inherited` (ROBO-kzyfejcv).

* `robots_validate_text()` and `robots_validate_url()` warn, as `rule_lowercase_escape`, on a lower-case percent-escape in an Allow or Disallow pattern, which Google matches only in upper case (ROBO-kormmfyg).

* `robots_validate_url()` notes a 2xx status other than 200, such as 203, with an info `acquisition_http_other_2xx` naming how Google, Yandex and Bing read it (ROBO-yvhqvthd).

* `robots_validate_text()` reports `rules_after_nul_removal` instead of `no_rules` when rules appear only once NUL bytes are dropped, as in UTF-16 files (RFC 9309 §2.3) (ROBO-igrkabdb).

* `robots_validate_text()` and `robots_validate_url()` warn, as `rule_inner_whitespace`, on whitespace inside an Allow or Disallow pattern, which matches no request URL (RFC 9309 §2.2) (ROBO-dlgeqluf).

* `robots_validate_url()` reports a robots.txt fetch that redirected to another path, host or site (RFC 9309 §2.3.1.2) (ROBO-gokbvzcb).

* `robots_validate_text()` and `robots_validate_url()` report `invalid_utf8` on each line holding the bytes, and bytes only a comment holds as the new `invalid_utf8_comment` warning (RFC 9309 §2.3) (ROBO-sniltuap).

* `robots_validate_text()` reports a `Content-Signal` line as `content_signal_directive`, not `unsupported_directive`: an expired draft no crawler documents honoring (ROBO-fqkgreev).

* `robots_validate_text()` warns `rule_cut_by_comment` when a `#` with no space or tab before it starts a comment inside an Allow or Disallow value, cutting the rule there (ROBO-gjhpykcj).

* `robots_validate_text()` and `robots_validate_url()` warn `user_agent_cut` when a non-global User-agent value holds a character outside letters, `_` and `-`, naming the token Google's matcher reads (RFC 9309 §2.2.1) (ROBO-zvhrayhx).

* `robots_validate_text()` and `robots_validate_url()` warn (`accepted_directive_prefix`) on a key such as `DisallowAITraining`, which Google reads as Disallow by prefix (ROBO-xglcoagv).

* `robots_validate_text()` and `robots_validate_url()` warn with `misplaced_byte_order_mark` on a byte-order mark after the start of the file, which hides the directive on its line (ROBO-atkmqcov).

* `robots_validate_text()` and `robots_validate_url()` warn, as `rule_escaped_unreserved`, on a rule that percent-escapes an unreserved character such as `%7E`, which Google never matches against `~` (RFC 9309 §2.2.2) (ROBO-gaczsrgj).

* `robots_validate_text()` and `robots_validate_url()` warn with `html_body` when the body looks like an HTML page, not a robots.txt (ROBO-ccfsanhq).

* Text entry points no longer alter an unmarked non-ASCII `robots_txt` under `LC_ALL=C`; it is read as UTF-8, as in a UTF-8 locale (ROBO-tipzbglv).

* The `robots` frame of `robots_fetch()` and `allowed_by_robots_*()` gains `terminal_redirect_reason` and `safety_block_reason`; `robots_validate_url()` explains redirect, transport and safety outcomes per engine with their own codes instead of `acquisition_failed` (ROBO-bsloeclp).

* Under the v1 `google` ruleset and matcher backend, a robots.txt cut at `max_bytes` with at least 512,000 bytes stored is now matched on its first 512,000 bytes instead of resolving `incomplete_evidence` (ROBO-ptibdnvy).

* Under the v1 `yandex` ruleset, a robots.txt cut at `max_bytes` with at least 512,000 bytes stored now resolves `allow_all`, as a file over Yandex's 500 KB limit; the `yandex` policy revision follows (ROBO-arrtietl).

* `robots_validate_url()` reports a 4xx, 429, 5xx or 1xx robots.txt with its own code, naming the status and what Google, Yandex and Bing may do (ROBO-ybzbxfml).

* The v1 `google` matcher now reads at most a body's first 512,000 bytes (Google's 500 KiB, not 524,288), up to the last complete line; `matcher_input_bytes`, `policy_body_limit_bytes` and the google policy revision follow (ROBO-phfbpfiy).

* `robots_validate_text()` and `robots_validate_url()` report, as info, an exact duplicate Allow or Disallow for the same crawlers, which has no effect (ROBO-xexjgecr).

* `robots_validate_text()` and `robots_validate_url()` warn when a Disallow has an identical Allow, which wins the tie, so `Allow: /` plus `Disallow: /` blocks nothing (RFC 9309 §2.2.2) (ROBO-fdhmlvwm).

* `robots_validate_text()` and `robots_validate_url()` report the `wildcard_rules_not_inherited` info for a named User-agent group lacking `User-agent: *` rules, which its crawler then ignores (RFC 9309 §2.2.1) (ROBO-gfjotdrr).

* An empty, comment-only or Sitemap-only robots.txt now validates with the `no_rules` info, not the `missing_user_agent` error; that error now needs rules without a User-agent (RFC 9309 §2.2.1) (ROBO-vxrzcqpe).

* `robots_validate_text()` and `robots_validate_url()` now warn on a sitemap value that is not an absolute `http`, `https` or `ftp` URL, and on Allow/Disallow patterns that never match or hold a literal `$` (ROBO-xblfzkid).

* The fetching functions and `robots_evaluate_url_v1()` gain `safety_level`; `"strict"`, the default, fetches as before. The v1 evidence gains `safety_level` and `fetch_allow_ranges` (schema `2026-11-08.1`) (ROBO-pezlychx).

* The `robots` frame of `robots_fetch()` and `allowed_by_robots_*()` gains `retry_after` and `retry_after_seconds`: the final response's `Retry-After` and its delay, so a caller can honor a 429 or 503 (RFC 9110 §10.2.3) (ROBO-cthdyvlk).

* The `robots` frame of `robots_fetch()` and `allowed_by_robots_*()` gains `content_type`, as received, and `content_flag`, which marks a body that looks like HTML, XML, JSON or binary; matching is unchanged (ROBO-nhuirvrd).

* Case-insensitive matching of product tokens and robots.txt directive names no longer depends on the session locale: under `tr_TR`, `I` no longer folds to `ı` (SEOR-tldlaxgq).

* `robots_fetch()` and every URL entry point now fetch through the `ssrfr` guard: a host name is resolved once, its addresses checked, and the connection pinned to them (ROBO-jbralthm).

* `ssrfr (>= 1.0.0.9000)`, installed from its GitLab repository through `Remotes`, replaces `httr2` in Imports.

* `timeout` is now one budget per origin, redirects included, as documented, rounded up to whole seconds (ROBO-tyhouhua).

* A 2xx robots.txt over `max_bytes` is now `fetched` as its first `max_bytes` bytes, then matched and validated up to its last complete line, not `body_too_large` (RFC 9309 §2.5) (ROBO-ldpahknv).

* Every `robots` frame gains a logical `body_truncated` column; `robots_validate_url()` reports a cut file in `body_truncated`, `limit_exceeded` and a `body_truncated` warning (ROBO-ldpahknv).

* A v1 evidence row over the ceiling now has `legacy_fetch_outcome = "fetched"`, `body_present`, `stored_bytes = max_bytes` and `body_truncated = TRUE`; `evidence_status` stays `incomplete` (ROBO-ldpahknv).

* `safety_block_reason` gains `userinfo`, `port`, `parse`, `multicast` and `reserved`, at engine schema revision `2026-11-05.1` (ROBO-jbralthm).

* Unique local IPv6 addresses (`fd00::/8`) are now refused as `private`; they were allowed (ROBO-jbralthm).

* A malformed or zoned IPv6 literal in a redirect `Location` is now refused as `parse`, not `malformed-address`; as an origin it stays `input_invalid` (ROBO-atvfjuuw).

* GCP's IPv6 metadata endpoint `fd20:ce::254` is now refused as `cloud-metadata` (ROBO-xzbyxipg).

* A 3xx other than 301, 302, 303, 307 or 308, or one with several `Location` fields, is now `redirect_error` with `no_location`; any other response with several `Location` fields is now `network_error` (ROBO-jbralthm).

* A 3xx whose body exceeds `max_bytes` is now `body_too_large`, not followed: `ssrfr` keeps no `Location` from it. A 4xx or 5xx keeps its status outcome whatever its body size (ROBO-jbralthm).

* A response header may take up to 64 KiB and 256 fields; over either it is a `network_error` (ROBO-jbralthm).

* `fetch_user_agent` must now be a valid HTTP field value: a control character or leading or trailing whitespace is a call-level error (ROBO-jbralthm).

* Validator: `rule_escaped_unreserved` says an escaped `%2E` that is a whole path segment is a dot segment, which Chrome, Node fetch and curl/libcurl 8.13.0 and later remove before requesting (ROBO-zaiepmdx).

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
