# `robotstxtr` Test Suite Audit & Refactor Specification

**Date:** 2026-12-07 (rev 2 — incorporates Claude Opus 5.5 review & parallel shadow-suite cutover model; amended on commit to `design/` against `0b6b4bc`: oracle rules in §2, non-divergence distinctions in §3, extra fault injections in §6, the fleet-gate constraints on the switch in §6, corrected counts, and the Packaging / CRAN note's reversal, which no longer lists `^tests/testthat-v2$` in `.Rbuildignore`; amended 2026-12-08 by the maintainer's decision: §3's catalog rows brought in line with the dated engine evidence in `design/engine-disagreements.md`, `design/engine-profiles.md` and `design/rfc9309-matcher.md`, ROBO-voxpaddg, and §4's `max_bytes` and `http_status` case fields, ROBO-nukposhj)
**Scope:** `robotstxtr` (`tests/testthat/`, 186 test files at audit time, 187 at `0b6b4bc` + 11 helper/fixture R files; noting the vendored C++ boundary with sibling repos `robotstxt-cpp-bing` and `robotstxtyandex`).
**North Star:** Build a parallel, executable specification (**Layer 1:** language-agnostic JSONL compliance suite; **Layer 2:** thin R-layer behavioral contracts) that runs alongside the legacy suite until coverage, fault-injection, and soak criteria pass—then flip the switch and retire the legacy debt.

> **Success criterion:** Treat line reduction (~80% / ~15 kL) as an **outcome**, not a target. The real gate is: **every behavioral invariant in the migration ledger has an explicit owner, `covr` coverage stays within tolerance, and every deliberate parser fault is caught.**

---

## 1. Executive Diagnosis

`robotstxtr` exports **15 functions** and **5 `print` methods** (`NAMESPACE`), yet carried, at audit time, **186 `test-*.R` files (77,232 lines, 3,263 `test_that()` blocks)** plus **11 helper/fixture R files (2,822 lines)** — **80,054 lines of R test code** (~5,300 lines per exported function).

The audit across all 7 domain buckets found that **~80% of this code is technical debt** that slows iteration, breaks on harmless wording or internal refactors, and obscures the genuine parser compliance rules buried inside it.

### Footprint: Current vs. Target

| Bucket | Domain | Current Files / Lines | Target Files / Lines | Reduction | Primary Bloat Drivers |
|---|---|---:|---:|---:|---|
| **1** | Core Matcher Compliance & Engine Fidelity | 50 / 18,316 | ~10 + Layer 1 JSONL / ~3,000 | −84% | 15 validator/rewrite-oracle files (6.7kL), 68 corpus-verifier mutation tests, 3-layer Bing/Yandex duplication, 5 `allowed_by_robots_text` milestone files |
| **2** | URL Preprocessing, Escaping, Query, Anchor & Origin | 25 / 15,034 | ~5 + Layer 1 JSONL / ~2,100 | −86% | 8,938L (9 files) of copy-pasted cross-rule `today` validator snapshots & prose builders; 7 fragmented escape/dot-segment files; `deparse()` MD5 pins |
| **3** | Byte-Level, Lexical, Encoding, Size/Limit & Body | 33 / 13,693 | ~8 + Layer 1 JSONL / ~2,500 | −82% | 5,254L of ~90% diagnostic-prose policing; 1,628L of private `dev/corpus/` tests; 5 NUL / 4 size / 4 body-sniff / 2 BOM files |
| **4** | User-Agent, Presets, AI/Reader Tokens, Signals & Sitemap | 25 / 10,977 | ~10 / ~1,960 | −82% | 1,898L SHA-digest pin matrix; 736L cartesian lookalike sweep; 10+ files with multi-sentence `d$message` template builders; 4 prefix-key & 5 UA-cut files |
| **5** | Fetch, Acquire, HTTP/Redirects, Cache/Retry, SSRF & Security | 21 / 5,915 | ~7 / ~1,750 | −70% | Ticket micro-files (5 fetch/acquire, 8 SSRF/safety, 3 redirect, 2 cache/retry); `ssrfr` internal vocabulary/date-pin checks; 180L `helper-security.R` self-tests |
| **6** | Validation, Diagnostics, Document/Fetch Compare & Corpus | 12 / 7,975 | 4 / ~980 | −88% | 2,312L of private `dev/corpus/` tests (0 exports); 3,353L of 3 delivery-unit `compare-documents` files with hardcoded tracker-ID placeholders |
| **7** | Doc/Prose/Legal Audits, Contracts, Seam Pins, Manifests & Helpers | 20 / 5,322 (+11 helpers / 2,822) | ~5 / ~1,300 (+helpers / ~1,400) | −67% | `Rd2txt()` help-page prose scraping; MD5 seam pins; CVE/OSV/Guide scanners; legal/vendor-manifest checks; 180L test-suite meta-linter |
| **Total** | **All `tests/testthat/` R code** | **197 / 80,054** | **~45–50 + Layer 1 JSONL / ~15,000** | **~−81%** | **Narrow documented exceptions only · 0 `fp` IDs · 0 MD5 seam pins · 0 `dev/corpus/` tests** |

*Line counts are from the audit, taken before `0b6b4bc`. At `0b6b4bc` the 187 test files (`test-query-slash-zhoqyxnx.R` landed after the audit) hold 77,913 lines and the 11 helper/fixture files 2,822 (10 `helper-*.R` plus `fixtures/google-fidelity-deehqhlc/cases.R`), 80,735 in all. The Phase -1 ledger re-measures; the bucket figures, and the 186 files and 3,263 blocks quoted elsewhere, are the audit's and are not re-derived.*

---

## 2. Seven Systemic Debt Patterns & Written Policy Exceptions

### Debt Patterns Found

1. **Diagnostic Prose & Cross-Rule Snapshot Policing (~24,000+ lines — #1 bloat driver)**
   - Dozens of 500–1,840-line files build 50–100-line English template helpers (`sp_pair_message`, `qp_message`, `ip_a`, `dc_replaces`, `wj_adidx_stacked`, `la_read_as`, `bsl_expected`, `ar_r1_observed`) and run `expect_identical(d$message, ...)`, singular/plural checks, and mention counts.
   - Bucket 2's 9 validator files (8,938L) additionally pin cross-rule `today = c(...)` vectors that break whenever any unrelated diagnostic is added.
2. **Ticket-Per-File Accretion & `fp`-ID Naming**
   - Nearly every test file ends in an 8-character tracker suffix (`test-<slug>-<fp-id>.R`) or milestone suffix (`-r2`..`-r9`), scattering single concepts across 3–13 files.
   - **Rule:** Zero `fp` issue IDs in new test filenames or descriptions. Anchor every test and fixture row to **normative provenance** (RFC 9309 clause, RFC 3986, WHATWG URL Standard, UTS #46, RFC 9110, RSL 1.0, vendor docs, Webmaster tester observation, or dated live probe).
3. **Non-Package Tooling, CI Gates & Research Scripts in `tests/testthat/` (6,868 lines)**
   - `dev/corpus/` research script tests (`3,940L`, 4 files, `sys.source()`, skipped under `R CMD check`, 0 exports), CVE/OSV/Guide scanners (`1,762L`), packaging/legal/vendor-manifest checks (`986L`), and a test-suite meta-linter (`test-timing-tier`, `180L`).
4. **Tautological, Circular & Migration-Scaffolding Tests (~6,500+ lines)**
   - Pre-refactor MD5 digest locks (`dest_digest`, `iw_digest`, `seam_digest`, `reader-token` 40-col SHA pin, `local_pre_rfc9309_matcher()`), `2,069L` of `skip_slow_tier()` prose-scraping rewrite oracles, 68 mutation self-tests of `verify_bing_corpus`/`verify_yandex_corpus`, `Rd2txt()` help-page prose scraping (`test-nul-claims`), `formals()`/`.row_names_info()` pins, and `70` `robotstxtr:::` calls in 9 files (seed the ratchet's legacy allowlist from a live count, not from this figure).
5. **3-Layer Vendored C++ Redundancy (Bing & Yandex, ~2,500 lines)**
   - `robotstxt-cpp-bing` (17kL C++ tests) and `robotstxtyandex` (5.2kL C++ + 7kL Python tests) already own C++ parser internals; `robotstxtr` repeats identical checks across native-binding, adapter, and public-facade files and replays the 442-case Yandex corpus twice.
6. **Doc, Help-Page & Metadata Policing**
   - `Rd2txt()` scraping (`test-nul-claims`), `design/engine-profiles.md#...` path pins (`test-engine-contract-v1`), `PROVENANCE`/`NOTICE` file reads inside matcher tests, `.txt` pre-commit hook checks inside edge-case tests.
7. **Wall-Clock Timing Ratios & Cartesian Sweep Bloat**
   - Flaky `system.time()` ratio gates (`ROBOTSTXTR_TIMING=1`) and a 736L single-test lookalike cartesian sweep (`test-user-agent-cut-sweep`).

### Narrow, Written Policy Exceptions (Avoiding Over-Correction)

Rather than brittle "zero prose / zero `:::`" absolutes, the new suite enforces **narrow, explicit exceptions**:

- **Diagnostic messages:** Keep **1 `expect_snapshot()` per diagnostic `code`** on its minimal canonical fixture (catching regressions in user-facing wording/singular-plural), plus **property checks on every validator fixture**: `message` is non-empty, valid UTF-8, contains the offending token or line number, and distinct arguments yield distinct messages (catching `sprintf` `%`, `NA`, or invalid UTF-8 formatting crashes without duplicating 50-line prose builders).
- **`print()` S3 methods:** Exempt from prose limits — their formatted output *is* the public contract; cover all 5 `print` methods with focused `expect_snapshot()` tests.
- **Cross-rule validator interactions:** On dedicated multi-rule fixtures, assert the **sorted set of `(code, line)` for that fixture only** (never cross-rule `today` vectors), plus global invariants: no duplicate `(code, line)`, deterministic ordering, and `robots_validate_text()` / `robots_validate_url()` / `robots_validate_full()` parity on the same body.
- **Internal `:::` calls:** The legacy suite holds 70 `robotstxtr:::` calls in 9 files across all buckets. Forbidden by default, with an **explicit, named allowlist** if an internal verifier (e.g., `verify_bing_corpus` / `verify_yandex_corpus`) stays inside the package rather than moving to `tools/`. Internal helpers like `destination_robots` are tested strictly through public entry points (`robots_fetch()` / `allowed_by_robots_url()` + `webfakes`). Allowed direct calls: `new_fetch_settings()` and `acquire_robots()` (`test-fetch-setting-checks.R`: an incomplete settings value must stop before any request, which no public call can produce), the same two with `capture_start()` (`test-robots-capture.R`: a capture under a request budget, which no public call combines) and `check_evidence_v1()` (`test-evidence-schema.R`: malformed evidence frames).
- **Module entry points:** A module that one reading of the file goes through may be tested directly at its main entry points, where a public function shows only part of what it returns. Small helpers behind them are not. Named so far: the Google body reading (`R/google-body.R`, in `test-google-body.R`: the window, the reading, and the line, name, value and agent-token functions its callers use), the line kinds the validator takes from Bing's and Yandex's parsers (`test-binding-bing.R`, `test-validator-group-rules.R`), and redirect reach (`redirect_reach_v1()` in `R/redirect-reach.R`, in `test-redirect-reach.R`: two of its four answers decide alike under some rulesets, so no public result tells them apart), and the validator's list of checks with its runner and result adapters (`R/validation-checks.R`, in `test-validation-checks.R`: no document shows that a skipped check was not evaluated).
- **Adversarial complexity guards:** Replace flaky `system.time()` ratio tests with **1 adversarial test per engine** under a generous `setTimeLimit()` (many `*`/`$`, ~512 KiB bodies, long lines) or a deterministic work-budget/operation counter check.
- **Vendor-drift & corpus-tamper integrity:** Keep vendor-manifest SHA-256 verification as a **required CI job** (never manual-only), and pin a `sha256` + `case_count` manifest for `inst/bing-corpus/cases.json` and `inst/yandex-corpus/cases.json` checked by the Layer 1 runner (data-integrity pin, not a seam pin).

### Oracle Rules for `tests/testthat-v2/` (Avoiding False Assurance)

Fewer lines are no gain if the new tests cannot fail. Every `v2` expectation follows these rules, and the review of each Layer 2 file checks them:

- **No fact supplied by a fake.** Legacy `helper-fake-ssrfr.R` (`fake_fetch()`) builds the request it hands to a test handler with `method = "GET"` and `headers = list()` hard-coded, so `test-robots_fetch-r6.R` ("no auth/cookie headers are forwarded") and `test-cache-headers-zleohwyz.R` assert values the fake made up, not values production sent. The `v2` copy of the helper either drops those fields or fills them from the request production actually passes. Method, `Authorization`, `Cookie`, userinfo and cache-validator forwarding, including across a redirect, are asserted only on a loopback `webfakes` server (`test-fetch-wire.R`, `test-redirect-policy.R`), which sees the real outgoing request.
- **No same-path oracle.** An expected value computed through the code under test proves wiring, not behavior. Two legacy cases: `test-google-batch-iooslxvj.R` compares the Google batch with the row matcher on refused inputs, but `match_google_batch_v1()` hands any batch `google_batch_refused_v1()` flags to that same row matcher; and `test-validate-full-zaefexrc.R` derives `robots_validate_full()`'s expected rows through `vf_found()`, a test helper that calls the same private diagnostic functions. In `v2`, refused inputs get literal error classes and row statuses, and full validation uses a fixture whose late finding (past the default work budget) is known independently. Batch-versus-row parity on valid inputs stays in `test-binding-google.R` as an adapter check, labeled as such.
- **Every assertion can fail.** Legacy examples that cannot fail on the fault they guard: `lengths(gregexpr(...)) == 1` fails on two matches but cannot detect absence (R returns `-1`, length 1, when nothing matches; `test-query-index-note-jnnnkyat.R`), a column's length compared with the same frame's row count (`test-unreachable-local-jqwukcog.R`), and checks run over constants the test itself declared (`test-package-legal-audit-svbsdjns.R`). The proof for a new `v2` case is the one the fault-injection gate uses: break the behavior, see it fail.
- **Expectations come from evidence, not from the old runner.** The Phase -1 validator tuples and legacy outputs seed candidate rows; a row enters `v2` once reviewed against its provenance. Where legacy output and the evidence disagree, the case is recorded in the migration ledger as a divergence and left out of `v2` until the separate behavior fix lands; `v2` never copies the legacy answer, and child issues that require `v2` to pass are not blocked by it. A Layer 1 `expect` entry is never produced by running the engine under test; the vendor corpus replays take their expectations from the upstream `cases.json` files.

---

## 3. Protected Cross-Parser Divergence Catalog (DO NOT COLLAPSE AWAY)

Every row below represents a **genuine behavioral divergence** across engines. Each Layer 1 JSONL case is tagged with `families: [1..15]`, and a Layer 1 meta-test asserts that **every family 1–15 has at least one case where engines actually disagree**, preventing silent erosion during future edits.

| # | Behavior Area | RFC 9309 | Google (`google/robotstxt`) | Bing (`robotstxtbing`) | Yandex (`robotstxtyandex`) | ChatGPT (`ChatGPT-User`) / Claude (`Claude-User`) | Normative Provenance |
|---|---|---|---|---|---|---|---|
| 1 | **Empty `Disallow:` with later `Disallow: /`** | Inert (`default_allow`) under `p`, the match-everything reading staying in `C` (D12); later `Disallow: /` blocks under both | Inert; later `Disallow: /` blocks | Inert; later `Disallow: /` blocks | **Flips decision:** makes group effectively empty (`effective_empty_disallow`, allows all even with later `Disallow: /`) | Inherits underlying engine | RFC 9309 §2.2.2; Google C++; Bing & Yandex Webmaster testers |
| 2 | **Stacked `User-agent:` across non-rule lines** | Transparent: another record neither ends nor splits the run (§2.2.4; `required`, D8 of `design/rfc9309-matcher.md`) | Transparent (`Sitemap`/`Crawl-delay`/unknown do not break stack) | **Seals group** on any non-empty non-rule directive (`Crawl-delay`, `Sitemap`, `Host`, `Clean-param`, unknown); blank and comment lines stay transparent | **Ends the run** at any line that is not `User-agent`, blank and comment lines included, but skips a line with no colon (robotstxtyandex 0.6.0, #203; Y5: blank, comment and `Crawl-delay` finalized on two dates; `Sitemap`, `Host`, `Clean-param` and an unknown field on one) | Follows engine | RFC 9309 §2.2.1, §2.2.4; Bing & Yandex Webmaster testers (`design/engine-disagreements.md` class 1) |
| 3 | **Leading UTF-8 BOM (`EF BB BF`)** | Variant: `p` ignores it, and reading it as text is also in `R` (RFC 3629 §6; D1, `choice`) | Stripped at byte 0; line-1 `User-agent:` applies | **Not stripped;** hides line-1 `User-agent:` / `Sitemap:` (`AdIdxBot` has no `*` fallback; tester answer, a lead) | Skipped at byte 0 since robotstxtyandex 0.3.0 (Y1: served file finalized on two dates, submitted body a lead); line-1 `User-agent:` applies | Follows engine (Claude's replacement decoding reads a valid BOM byte for byte) | RFC 9309 §2.3; RFC 3629 §6; Google C++; Bing & Yandex Webmaster testers (`design/engine-disagreements.md` class 2) |
| 4 | **Wildcard `*` & `$` length / tie-breaking** | Most octets, what is counted being silent: `p` counts the canonical pattern's literal octets, `*` and `$` zero (D10, `choice`); `Allow` wins ties (SHOULD, D11) | Counts `*` and `$` in length (`/a*` ties `/ab`; `/*` beats `*`); `Allow` wins ties | Counts `*` and `$` in length; `Allow` wins ties | **Excludes `*` and final `$`** from length (`/ab` beats `/a*`; inner `$` counts as literal byte) | Follows engine | RFC 9309 §2.2.2; Google C++; Yandex Webmaster tester |
| 5 | **Percent-escape hex case (`%2f` vs `%2F`)** | `%3c` equals `%3C` on both sides (RFC 3986 §2.1; `required`, D6) | Uppercases valid `%xx` in **rules** only (not targets): rule `%2f` matches `%2F` | Uppercases valid `%xx` in **rules** only (same as Google) | **Upper-cases the target's escapes and compares the rule as written** (robotstxtyandex 0.3.0, Y7, finalized on two dates): a lower-case rule `%3c` matches neither `/a%3cb` nor `/a%3Cb`; an upper-case rule matches both | Both upper-case percent-hex digits in the target (Claude observed 2026-11-26; ChatGPT in the request 2026-12-07, before matching inferred), then match as Google | RFC 9309 §2.2.2; RFC 3986 §2.1; Google/Bing matchers; Yandex analyzer (`design/engine-disagreements.md` class 11); agent probes (`design/engine-profiles.md` §5i) |
| 6 | **Raw non-ASCII bytes in rules (`/café`)** | Percent-encoding required for non-ASCII, on both sides (MUST) | `MaybeEscapePattern` encodes raw non-ASCII in rules to upper `%XX` (matches `/caf%C3%A9`, not raw `/café`) | **Raw rule inert** since robotstxtbing 0.2.0 (B3, a lead): a rule holding a character in U+00A0–U+00FF, a listed C1 control or a listed combining mark matches nothing; other code points still compare as bytes; the target is not escaped | **Raw rule matches nothing** (Y4, finalized on two dates); since robotstxtyandex 0.3.0 the target's bytes at or above `0x80` are written as upper-case `%HH`, so an escaped rule matches the raw and the escaped target | Google's matcher on valid UTF-8; **Claude** reads each invalid UTF-8 sequence as U+FFFD before parsing and matching (observed 2026-12-07 and 2026-12-08), where Google and **ChatGPT** read the bytes | RFC 9309 §2.2.2; Google C++ `MaybeEscapePattern`; Bing/Yandex testers (`design/engine-disagreements.md` class 6); `design/claude-reader-malformed-utf8.md` |
| 7 | **Reserved/unreserved escapes & truncated `%`** | An escaped unreserved octet in the target MUST be decoded (`%41` = `A`), and `p` decodes one in a rule too (D7, `choice`); only `%2F` ≠ `/` in the path is `required` (Fig. 4 row 1); comparing the other reserved octets as written is `p`'s reading (D5, `choice`; Fig. 4 row 2's readings stay in `C`); `%2A` and `%24` are never operators and equal a raw `*` or `$` in the target (Fig. 6) | Decodes no escape, unreserved or reserved, on either side: a `%7E` target misses a `~` rule and `%2F` never equals `/` (`design/target-encoding-matrix.md` s1–s4, t1–t4); trailing or pre-`*` truncated `%` (`/a%`, `/%7`) matches prefix; mid-pattern `/%zz` is literal `%` | Same raw ≠ escaped invariant: no escape decoded | Since robotstxtyandex 0.3.0 the target's unreserved escapes are decoded and the rule's kept (tester not run): a `%7E` target matches a `~` rule, a `%7E` rule matches nothing; `%2F` is never decoded | Follows engine (Claude upper-cases the hex digits only) | RFC 9309 §2.2.2, Fig. 4 & 6; RFC 3986 §2.2–2.3; `design/target-encoding-matrix.md` (s1–s4, t1–t4) |
| 8 | **URL preprocessing (`none` vs `rfc3986` vs `whatwg`)** | Target is path+query; `#fragment` stripped | Under `none`, Google slices at raw `;` in userinfo (`https://u;v@ex/x`); `rfc3986` collapses literal dot-segments only; `whatwg` also collapses `%2e`/`.%2E` & encodes WHATWG query-set (`'`→`%27`) | Does not slice `;` in userinfo; strips `#fragment` | Does not slice `;` in userinfo; strips `#fragment` | **Claude-User:** strips non-root trailing `/` & encodes query `/`→`%2F`; **ChatGPT-User:** keeps query `/` & `index.html` shortcut | RFC 3986 §5.2.4; WHATWG URL Standard; empirical AI probes (2026-11-26) |
| 9 | **NUL byte (`0x00`) in body** | Silent: `p` skips a line holding a NUL; ending the line at it and stripping it are also in `R` (D17, `choice`) | **Terminates line** at first NUL (`Disallow: /priv\0-x` → `/priv`; leading NUL hides rule; `Disallow:\0/a` → empty) | **Literal byte** in rule/line; parses past embedded NULs | **Literal byte** in rule/line; parses past embedded NULs | Follows engine | Google C++ `RobotsTxtParser`; Bing & Yandex matchers |
| 10 | **File-size ceiling & truncation** | A limit of at least 500 KiB (MUST); `p` reads 512,000 B and drops the cut line (D15); a cut fetched body forces `choice` basis on `parse_limit` (D30) | Parses the first 512,000 B: robotstxtr matches their complete lines, looking one byte past, so a line whose LF is byte 512,001 is kept by the v1 entry points and dropped under `max_bytes = 512000` (`allowed_by_robots_url()`'s default); a cut that stored ≥512,000 B is matched on that window | No Bing limit documented; robotstxtr's matcher reads the complete lines of the first 512,000 B, looking one byte past (Bingbot was observed to stop between 500,100 and 512,000 B, one host, December 2026; that a cut line is dropped is our choice; #238). Fetched cells `documentation_gap`, also for a cut that stored ≥512,000 B; a smaller cut `incomplete_evidence` | **Fetched body >512,000 B** (or ceiling-cut ≥512,000 B) → **`allow_all`**; supplied/local bodies still apply rules | **Claude-User:** ≤500,000 B ok; **≥500,001 B, or a ceiling cut that stored ≥500,000 B → whole-host `disallow_all`** even on `Allow: /`, counting the served bytes; **ChatGPT-User:** unmeasured, Google's window labeled as Google's | RFC 9309 §2.5; Google Search Central; Yandex Search docs; Claude live probe (`design/engine-profiles.md` §7) |
| 11 | **Product token grammar & UA truncation** | `[a-zA-Z_-]+` binds the crawler's own token; a file value outside it is silent: `p` skips the line, the prefix and opaque readings are also in `R` (`choice`) | **Truncates at first non-`[a-zA-Z_-]` byte** (`Mozilla/5.0`→`Mozilla`, `bingbot/2.0`→`bingbot`, `Perplexity\u2011User`→`Perplexity`) | `bingbot` followed by `/`, a space or `*` names bingbot (robotstxtbing 0.2.0, B2); any other value, and every `adidxbot` value, is read whole | The groups whose value is the longest case-insensitive prefix of `YandexBot/3.0`, at least `Yandex` long (`Yandex/1.0`, `Yandex extra` and `Yandex*` bind nothing) | Follows engine; ASCII-only case folding (`tr_TR` invariant) | RFC 9309 §2.2.1; Google C++; Bing & Yandex testers (`design/engine-profiles.md` §5; `design/engine-disagreements.md` class 3) |
| 12 | **Directive typos, prefix keys, whitespace & `\r`** | Strict directive names (`p` reads no misspelling; one-letter edits stay in `C`, D19), case-insensitive; CR, LF and CRLF each end a line; white space around `:` ignored | Accepts `Useragent`/`Disalow`/`Site-map`, prefix keys (`DisallowAITraining:`, `User-agent-x:`), ASCII-only trim (U+00A0/U+200B hides key), lone `\r` splits lines, 16,663 B line buffer | Exact directive names by contract (the tester's `Disallow` extensions, `User agent` and `Useragent` are OUT-OF-CONTRACT); CR, LF and CRLF each end a line since robotstxtbing 0.2.0 (crawl log) | Exact directive names; since robotstxtyandex 0.3.0 a space or tab before `:` is trimmed (Y3) and CR, LF and CRLF each end a line (Y6) | Follows engine | Google C++; Bing & Yandex testers (`design/engine-disagreements.md` classes 4, 7, 8, 13 and 14); RFC 9309 ABNF |
| 13 | **`index.htm*` fallback** | None | `Allow: /dir/index.htm*` (end-anchored) also allows `/dir/` | None | None | **ChatGPT** keeps `index.html` shortcut; **Claude** skips it | Google C++ `LongestMatchRobotsMatchStrategy`; live probes |
| 14 | **Crawler inheritance & special presets** | Exact match else `*` | 7 child tokens (`Googlebot-Image`, etc.) use `own -> parent -> *` without merging; 3 AdsBot/Mediapartners tokens are `exact_only` (ignore `*`) | `bingbot`'s own groups else `*`; `AdIdxBot` has no `*` fallback | Longest case-insensitive prefix of `YandexBot/3.0` (at least `Yandex`) else `*`; `YandexAdditionalBot` its own groups only | **`ChatGPT-User`** ignores own group & `*`, obeys `OAI-SearchBot` only; **`Claude-User`** uses `Claude-User -> *`; **`__usage_ai-training`** never inherits `*` | Google Common & Special-Case Crawler docs; OpenAI & Anthropic docs/probes; `draft-kelley-aipref-00` |
| 15 | **HTTP status & redirect policy** (one fetch layer for every engine: a 4xx/5xx over `max_bytes` keeps its status, a 3xx over it stays incomplete; `safety_level = "strict"` refuses an HTTPS→HTTP downgrade and private addresses, `"crawler"` follows a downgrade with a diagnostic and records an address refusal as `unreachable_local`) | 200 parsed; another 2xx and 206 `documentation_gap`; every 4xx, 429 included, `allow_all` (`application_choice` on §2.3.1.3's MAY); 5xx and unreachable `context_required` (complete disallow, subject to caching); follows at least 5 redirects, past them `allow_all` (`application_choice`) | 2xx parsed (206: policy `use_rules`, matcher `not_evaluated`); 4xx except 429 `allow_all`; 429 and 5xx `context_required` (stateful lifecycle), unreachable too (no fallback to a cached copy); past 5 redirects read as 404 | Every fetched cell `documentation_gap` | 200 parsed; any other status, 206 and 5xx included, `allow_all` (non-200 is open); unreachable and past 5 redirects `documentation_gap` | Unmeasured: 2xx read as Google's `use_rules`; 206, 4xx, 429, 5xx, unreachable and past 5 redirects `documentation_gap` | RFC 9309 §2.3, §2.3.1.2–2.3.1.4; Google & Yandex docs (`design/engine-profiles.md` §3, §4, §5i); RFC 6890/4291/4007; PSL |

### Non-Divergence Distinctions (Also Protected)

Some distinctions hold even where every engine agrees, so the family meta-test cannot guard them. Each needs its own Layer 1 rows or Layer 2 cases, and merging them by identical bytes or identical decision loses coverage:

- **Input surface.** The same bytes as supplied input (text or raw bytes), a complete fetched body and a ceiling-cut fetched body can need different expectations (Yandex's fetched-size `allow_all` in family 10 applies to a fetched body only). `size_status` cases carry an `input` field (`supplied` | `fetched` | `cut`) so one body can hold several rows.
- **Cutoff edges.** Rows below, at and above 500,000, 512,000 and 524,288 bytes (`allowed_by_robots_url()` defaults to `max_bytes = 512000L`; `robots_fetch()`, `robots_validate_url()` and `robots_evaluate_url_v1()` default to `524288L`, so they reveal different bytes at that edge), including a rule whose terminating LF falls just across the edge: test the rule ending, not only the body size.
- **No-decision states.** `unknown`, `documentation_gap`, unsupported profile, invalid input and unavailable backend each stay what they are; none is turned into `allow`.
- **Line attribution.** CR–NUL–LF must not renumber later lines (`test-nul-hidden-rules-ctdkqawi.R`); the winning line and the raw rule bytes are asserted apart from the decision where the surface promises them.
- **Reader transformations.** Claude-User's trailing-slash strip, an escaped slash (`%2F`) and a slash inside the query are three transformations with three rows; a generic encoding parameterization must not merge them.

---

## 4. Target Architecture: 3-Layer Executable Specification

### Layer 1: Unified Language-Agnostic Compliance Suite (`tests/spec/` + 2 thin R runners, ~1,500–2,000L total)

Instead of mixing CSV, TSV, JSON, and raw `.txt` files (which invite R `read.csv()` `NA`/`T`/`F` coercion bugs, TSV tab-escaping issues, and git/editor CRLF/BOM mangling), **unify Layer 1 into one versioned JSONL schema**:

- **`tests/spec/schema.json`** — JSON Schema (`spec_version: "1.0"`) validating every line of the JSONL suite.
- **`tests/spec/compliance.jsonl`** (~650–800 single-line JSON cases, easy to git-diff and consume from any language):
  - `id`: stable normative slug (no `fp` IDs), e.g., `bom-leading-ua-hidden`
  - `kind`: one of `"match" | "url_escape" | "lexical" | "size_status" | "origin_key" | "ua_lookalike"`
  - `families`: array of integers `[1..15]` linking the case to the Protected Divergence Catalog (empty `[]` for baseline/unanimous cases)
  - `body_hex` (hex-encoded bytes, immune to CRLF/BOM/NUL mangling) **or** `body_gen` (declarative generator for size-ceiling cases, e.g. `{"pad_to": 500001, "tail": "..."}`, never storing 500 KB blobs)
  - `target`, `user_agent`, `normalization` (`"none" | "rfc3986" | "whatwg"`), plus optional `requested_url` for `origin_key` cases (so key derivation and actual fetch target are verified together)
  - `input` (`size_status` cases only): `"supplied" | "fetched" | "cut"`, the input surface the expectation applies to
  - `max_bytes` (`fetched` and `cut` cases only): the `max_bytes` the case is fetched with through `robots_evaluate_url_v1()`, that function's default ceiling of 524,288 bytes when absent. A case at `512000` still runs `robots_evaluate_url_v1()` at that ceiling; `allowed_by_robots_url()`, whose default it is, is not called, and its own 512,000-byte window stays a Layer 2 case
  - `http_status` (`fetched` cases only): the status the loopback server answers with, 200 when absent; a 3xx answers every request with a `Location` to a new path, so the chain runs past the five-hop budget (family 15). Only the 3xx values the fetcher follows (301, 302, 303, 307, 308) are allowed; the runner's shape check refuses any other. An HTTPS→HTTP downgrade cannot be served on the plain-HTTP loopback server and stays a Layer 2 case
  - Family 15's "a 4xx/5xx over `max_bytes` keeps its status" is Layer 2 by construction: `http_status` goes only on a `fetched` case, whose body must fit `max_bytes`, and a `cut` case, the only one over it, is always served with 200
  - `expect`: object keyed by engine **`{rfc9309, google, bing, yandex, chatgpt, claude}`**. Each engine entry carries its own `{decision, basis, provenance}` (or `"allowed": [...]` where RFC 9309 permits multiple interpretations, or `"unverified"` for known live-tester gaps; absent key = not applicable, never a guess).
- **`tests/spec/corpus-index.json`** — references `inst/bing-corpus/cases.json` (243 cases) and `inst/yandex-corpus/cases.json` (442 cases) in their upstream vendor schemas, pinning each file's `sha256` and `case_count` as a data-integrity guard.
- **Generated lookalike table** (`kind: "ua_lookalike"` in `compliance.jsonl` or `tests/spec/ua-lookalikes.jsonl`): covers every Unicode lookalike/truncation class systematically, replacing the 736L single-test cartesian sweep without losing class coverage.
- **2 thin R spec runners** (~450L total):
  - `test-spec-compliance.R`: validates `compliance.jsonl` against `schema.json`, runs all 6 `kind`s across all 6 engines, and runs the **divergence-family meta-test** asserting every family `1..15` has ≥1 case with genuine cross-engine disagreement.
  - `test-spec-vendor-corpora.R`: verifies `corpus-index.json` `sha256` + `case_count`, then replays Bing (243) and Yandex (571 since #203) **once** each through the public facade.

### Layer 2: Thin R-Layer Behavioral & Binding Contracts (~35 files, ~11,500–12,500L total)

#### Export & S3 Method Ownership Map (All 15 Exports + 5 `print` Methods)

Every public symbol in `NAMESPACE` has an explicit owning file in Layer 2 before any legacy test is retired:

| Exported Symbol / S3 Method | Owning Layer 2 File(s) |
|---|---|
| `allowed_by_robots_text` | `test-allowed_by_robots_text.R` |
| `allowed_by_robots_url` | `test-allowed_by_robots_url.R`, `test-fetch-destination-robots.R` |
| `as_legacy_robots_decisions_v1` | `test-engine-contract.R` (conversion parity & schema contract) |
| `robots_body` | `test-robots_body.R` |
| `robots_compare_documents` | `test-robots_compare_documents.R` |
| `robots_compare_fetches` | `test-robots_compare_fetches.R` |
| `robots_engine_contract_v1` | `test-engine-contract.R`, `test-bounded-profile-conformance.R` |
| `robots_engine_contract_v2` | `test-engine-contract.R` (v2 status set & capability contract) |
| `robots_evaluate_text_v1` | `test-spec-compliance.R`, `test-engine-dispatch.R`, `test-reader-token-model.R`, `test-crawler-tokens.R` |
| `robots_evaluate_url_v1` | `test-fetch-http-contract.R`, `test-safety-policy.R`, `test-fetch-destination-robots.R` |
| `robots_fetch` | `test-fetch-http-contract.R`, `test-fetch-wire.R`, `test-ssrf-guard.R`, `test-redirect-policy.R`, `test-content-type.R`, `test-http-cache-retry.R` |
| `robots_resolve_matcher_profile_v1` | `test-resolve-matcher-profile.R` |
| `robots_validate_full` | `test-robots_validate.R` |
| `robots_validate_text` | `test-robots_validate.R`, `test-validator-url-rules.R`, `test-validator-lexical-rules.R`, `test-validator-group-rules.R`, `test-ai-and-license-signals.R`, `test-sitemap-host.R`, `test-long-key-cache.R` |
| `robots_validate_url` | `test-robots_validate_url.R`, `test-safety-policy.R` |
| `print.robots_decisions` | `test-print-methods.R` (snapshots) |
| `print.robots_engine_decisions_v1` | `test-print-methods.R` (snapshots) |
| `print.robots_fetch_comparison` | `test-print-methods.R` (snapshots) |
| `print.robots_fetches` | `test-print-methods.R` (snapshots) |
| `print.robots_validations` | `test-print-methods.R` (snapshots) |

#### Layer 2 File Groups

| Area | Target Files (~Lines) | What It Covers |
|---|---|---|
| **C++ Bindings, Dispatch & Contracts** | `test-binding-google.R` (~150L), `test-binding-bing.R` (~160L), `test-binding-yandex.R` (~180L), `test-engine-dispatch.R` (~120L), `test-engine-contract.R` (~300L), `test-resolve-matcher-profile.R` (~220L), `test-bounded-profile-conformance.R` (~350L), `test-adversarial-limits.R` (~120L) | Parse-once, batch/row parity, `raw(0)` vs `NULL`, `NA`/error-row ordering, non-UTF-8/NUL survival, Yandex target extractor, adapter isolation & behavioral swap sentinels, `robots_engine_contract_v1`/`v2` & `as_legacy_robots_decisions_v1`, BP1–BP11 & RP1–RP12, 1 generous `setTimeLimit()` adversarial guard per engine. |
| **Public Facades, Presets & URL API** | `test-allowed_by_robots_text.R` (~200L), `test-allowed_by_robots_url.R` (~200L), `test-reader-token-model.R` (~280L), `test-crawler-tokens.R` (~170L), `test-product-token-grammar.R` (~220L), `test-user-agent-cut.R` (~250L), `test-url-preprocessing-api.R` (~400L), `test-escape-families.R` (~180L), `test-print-methods.R` (~120L) | Legacy facades, `chatgpt`/`claude` reader presets, Google child→parent→`*` & AdsBot `exact_only`, RFC 9309 §2.2.1 token grammar, UA truncation/browser UAs, `url_normalization` 2048 B cap & `url_steps` override, escape-family classification, `print.*` S3 snapshots. |
| **R Runtime & Body Decoding** | `test-r-encoding-locale.R` (~300L), `test-robots_body.R` (~160L), `test-body-sniffing.R` (~280L) | `LC_CTYPE=C` unmarked UTF-8, `latin1`/`bytes`, `raw` vs `character` parity, ASCII case folding, `robots_body()`, gzip/zlib/zstd/UTF-16/32/HTML/XML/JSON sniffing. |
| **Fetch, HTTP, Redirects, SSRF & Security** | `test-fetch-http-contract.R` (~350L), `test-fetch-wire.R` (~180L), `test-fetch-destination-robots.R` (~350L), `test-ssrf-guard.R` (~220L), `test-safety-policy.R` (~260L), `test-redirect-policy.R` (~240L), `test-crawler-downgrade.R` (~130L), `test-content-type.R` (~260L), `test-http-cache-retry.R` (~200L) | RFC 9309 §2.3 status taxonomy, `webfakes` wire limits & duplicate `Location`, `destination_robots` via public fetch + `webfakes`, SSRF/IPv6/zoned/metadata/Turkish-locale refusals, `strict` vs `crawler` matrix, `fetch_allow_ranges`, PSL cross-site & HTTPS downgrade, RFC 9110 `Content-Type` / `Retry-After` / cache headers. |
| **Validation & Diagnostics** | `test-robots_validate.R` (~300L), `test-robots_validate_url.R` (~150L), `test-validator-url-rules.R` (~600L), `test-validator-lexical-rules.R` (~400L), `test-validator-group-rules.R` (~250L), `test-ai-and-license-signals.R` (~300L), `test-sitemap-host.R` (~160L), `test-long-key-cache.R` (~62L) | Structured `(code, severity, line)` tables + 1 `expect_snapshot()` per diagnostic `code` + message property checks (non-empty, valid UTF-8, token/line present) + multi-rule sorted `(code, line)` fixtures + global parity/no-duplicate/work-budget/elision suite + R 10 KiB env-name crash guard. |
| **Comparison** | `test-robots_compare_fetches.R` (~180L), `test-robots_compare_documents.R` (~350L) | Budgeted fetch comparison & variant isolation; offline document comparison (dedup, cross-reader isolation, decision/rule diffs, derived probes, recurrence) with zero tracker-ID placeholders or internal mocks. |
| **Helpers** | `helper-fake-ssrfr.R` (201L), `helper-edge-hex.R` (17L), `helper-spec-runner.R` (~150L) | Shared HTTP mock, hex decoder, and Layer 1 JSONL spec runner. |

### Layer 3: Relocated Out of `tests/testthat/` (Required CI Jobs & `dev/`)

| Category | Current Files (Lines) | Destination & Gate Requirement |
|---|---|---|
| **Private Corpus Research Tooling** | `test-corpus-harness-qbxsydcf.R`, `test-corpus-import-jcyhdqbw.R`, `test-encoding-inventory-orajbfhj.R`, `test-encoding-experiment-ybiyyffa.R` (3,940L) | `dev/corpus/tests/` (run manually when modifying `dev/corpus/`) |
| **Supply-Chain CVE Scanners** | `test-security.R`, `test-guide.R`, `test-osv.R`, `helper-security.R`, `helper-guide.R` (1,762L) | `tools/ci/security-audit/` — **wired into T2 / weekly `osv-audit.yml` CI jobs** |
| **Packaging, Legal & Vendor Manifests** | `test-package-legal-audit-svbsdjns.R`, `test-bing-vendor-manifest-lpedsigv.R`, `test-vendor-manifest-verify-zfhakxcn.R` (986L) | `tools/ci/vendor-and-legal/` — **wired as a required CI job** (so vendor C++ drift is caught automatically) |
| **Corpus Verifier Tests** | Mutation tests from `test-bing-corpus-onwulhga.R`, `test-yandex-corpus-novczgii.R` | `tools/ci/corpus-verify/` (~5–8 focused tamper tests: missing, extra, duplicate, modified expectation, reordered) or named `:::` exception |

---

## 5. Complete Legacy File Disposition Matrix (186 Test Files + 11 Helper/Fixture Files)

*(All legacy files remain untouched during the parallel shadow period until cutover in Section 6; this matrix defines each file's final fate at cutover.)*

- **Retire outright at cutover (pure debt, zero unique behavioral invariants):** `test-rewrite-oracle-ndiuemji.R`, `test-rewrite-oracle-dkkbwzur.R`, `helper-rewrite-oracle.R`, `test-matcher-seam-pin-bukqpjli.R`, `helper-matcher-seam-pin-bukqpjli.R`, `helper-matcher-registry-bukqpjli.R`, `test-engine-status-set-v2-zcgprxtq.R`, `test-native-build-wiring-mzwcditw.R`, `test-bing-nonregression-onwulhga.R`, `test-yandex-identity-fidelity-huhaxrtp.R`, `helper-corpus-tamper.R`, `test-timing-tier-akiaxfqp.R`, `helper-timing-guard.R`, `helper-slow-tier.R`, `test-user-agent-cut-sweep-jsecjjyo.R` (replaced by Layer 1 `ua_lookalike` table).
- **Relocate to `dev/` or `tools/ci/` (before cutover, verified green first):** the 4 `dev/corpus/` files, 5 CVE/security/guide/osv files, 3 legal/vendor-manifest files.
- **Replaced by Layer 1 `tests/spec/compliance.jsonl` + `corpus-index.json`:** `test-rfc9309-matcher-tcgppljp.R`, `test-engine-disagreements-glssaxva.R`, `test-precedence-ties-kbrzbccu.R`, `test-edge-cases-mxermwed.R`, `test-google-fidelity-deehqhlc.R` (+ `cases.R`), `test-library-comparison-dqqkvwts.R`, `test-google-nul-line-end-pvqrfvol.R`, `test-google-index-fallback-yuqtnqbj.R`, `test-google-target-escape-kcyfplaz.R`, `test-google-source-audit-zjkemhjf.R`, `test-upstream-matcher-cases-r9.R`, `test-empty-path-directives-r9.R`, `test-typo-forms-cebntmjs.R`, `test-reserved-escapes-nchzlupa.R`, `test-url-preprocessing-bnvdmdjr.R` (matrices), `test-fragment-convergence-irdjzbay.R`, `test-origin-case-fold-lpsmbnmp.R`, `test-origin-empty-authority-ujuviczh.R`, `test-robots_origin-r5.R`, `test-size-status-etlkvljs.R`, `test-claude-size-refusal-osdvlmma.R`, `test-truncated-robots-ldpahknv.R`, `test-cut-skips-mgwiemtw.R`, `test-google-cut-prefix-ptibdnvy.R`, `test-google-url-window-uwveumyp.R`, `test-yandex-edge-matrices-qfytjxev.R`, `test-yandex-cut-file-arrtietl.R`, `test-yandex-size-line-wjgpdpcv.R`, `test-bing-corpus-onwulhga.R`, `test-yandex-corpus-novczgii.R`, plus matcher rows from escaping/NUL/BOM files.
- **Replaced by Layer 2 R-layer behavioral contracts:** all remaining ~115 ticket-era validator, binding, facade, fetch, SSRF, redirect, content-type, cache/retry, and comparison files (see Section 4 target mapping).
- **Port cleanly into `testthat-v2/` (strip `fp` suffixes & minor prose/plumbing):** `test-bounded-profile-conformance-gcnlckao.R`, `test-resolve-matcher-profile-nvuwpktu.R`, `test-product-token-grammar-mtmkpwuf.R`, `test-url-steps-override-kcyfplaz.R`, `test-disagreement-escape-families-omdhzehf.R`, `test-crawler-downgrade-lwdxzdhw.R`, `test-long-key-cache-bdtxmqct.R`.

---

## 6. Parallel "Shadow Suite" Architecture & Flip-the-Switch Cutover

Instead of rewriting `tests/testthat/` in place (which risks silent coverage drops, broken cross-helper dependencies like `local_pre_rfc9309_matcher()`, and half-migrated states), build the new executable specification as a **parallel test backend** that runs side-by-side with the legacy suite until every confidence gate passes, then flip the switch in one clean commit.

### Directory Layout During Parallel Run

```text
tests/
├── testthat.R              # Switch dispatcher (ROBOTSTXTR_TEST_SUITE=legacy|v2|both)
├── testthat/               # Legacy suite (untouched during build & soak)
├── spec/                   # Layer 1: language-agnostic JSONL + schema.json + corpus-index.json
└── testthat-v2/            # Layer 2: new R behavioral contracts + Layer 1 runners + 3 helpers
```

### The Switch (`tests/testthat.R`)

```r
suite <- Sys.getenv("ROBOTSTXTR_TEST_SUITE", unset = "legacy")
if (suite %in% c("legacy", "both")) {
  testthat::test_check("robotstxtr")
}
if (suite %in% c("v2", "both")) {
  testthat::test_dir(
    path = "testthat-v2",
    package = "robotstxtr",
    load_package = "installed",
    stop_on_failure = TRUE
  )
}
```

- **Packaging / CRAN note:** During the build phase, keep `legacy` as the default so CRAN tarballs and `R CMD check` don't pay 2x test time prematurely. Do not list `^tests/testthat-v2$` in `.Rbuildignore`: `R CMD check` runs from the built package, so `ROBOTSTXTR_TEST_SUITE=v2` (which must pass) would find no directory there. In local dev, run `ROBOTSTXTR_TEST_SUITE=v2` for fast iteration and `ROBOTSTXTR_TEST_SUITE=both` during the soak period.
- **Fleet gate constraints:** `.fleet-ci/gate` passes only a fixed environment into its container (`HOME`, `R_PKG_CACHE_DIR`, `PKG_SYSREQS` and its `CHECK_ENV` set), so a host `ROBOTSTXTR_TEST_SUITE` never reaches the check and the gate always runs the default, `legacy`. Running `v2` or `both` there needs a change to the default in `tests/testthat.R` , not a shell variable; a per-job CI variable reaches only the CI template jobs, never the local `.fleet-ci/gate` that decides merges. Under `both`, the gate's verdict reads only the **last** `[ FAIL n | WARN n | SKIP n | PASS n ]` line and the last "Skipped tests" section of `testthat.Rout`, so the `v2` summary masks the legacy one: a legacy skip whose reason is not on `.fleet-ci.yml` `allowed_skips` passes unseen (a legacy FAIL still errors out of `test_check()` and fails the check).
- **No cross-pollution:** `testthat-v2/` has its own 3 helpers (`helper-fake-ssrfr.R`, `helper-edge-hex.R`, `helper-spec-runner.R`) and never depends on legacy `tests/testthat/helper-*.R`.

### Phased Execution Plan (`P-1` → `P3` → Cutover)

1. **Phase -1 — Baseline, Ledger & Ratchet Guardrails (No Legacy Edits Yet)**
   - Record baseline `covr::package_coverage()` per function (`R/` and `src/` glue) on `legacy`.
   - Snapshot current validator `(code, severity, line)` tuples across all legacy validator fixtures (to mechanically seed Phase 2).
   - Initialize `_scratch/test-audit/migration-ledger.csv` mapping every legacy `test_that()` to its future `v2` case ID (or written retirement reason).
   - Install the **ratchet linter** immediately in CI/pre-commit (enforced strictly on `tests/testthat-v2/` from day 1: no `fp` IDs, no `Rd2txt()`/doc reads, no unallowlisted `:::` calls; warn-only allowlist on legacy `tests/testthat/`).
2. **Phase 0a — Wire Relocated CI Gates First**
   - Stand up `dev/corpus/tests/`, `tools/ci/security-audit/`, and `tools/ci/vendor-and-legal/` (required CI job) and confirm each goes green in CI **before** removing anything from `tests/testthat/`.
3. **Phase 1 — Build Layer 1 (`tests/spec/`) & Fault-Injection Proof**
   - Author `schema.json`, `compliance.jsonl` (all 6 `kind`s, all 6 engines including `chatgpt` & `claude`, `families: [1..15]`), `corpus-index.json` (`sha256` + counts), and the 2 runners in `tests/testthat-v2/`.
   - Run `ROBOTSTXTR_TEST_SUITE=v2` and verify the divergence-family meta-test passes.
   - **Fault-injection gate:** Temporarily inject 5+ deliberate bugs (flip BOM strip, alter `*` specificity, shift 512,000 B cutoff, break Yandex empty `Disallow:`, break Claude 500,001 B refusal) and confirm `v2` catches every single one. Also inject: always-allow and always-disallow; Google's grammar used for Bing or Yandex; a `*` fallback given to `AdIdxBot`; Google's child→parent fallback dropped, or applied to an unrelated token; every URL normalized as `whatwg`; NUL dropped from the whole body; the cutoff counted in characters instead of bytes; a partial rule read across the cut; `unknown`/`documentation_gap` mapped to `allow`. Record which named case catches each fault; a failing source-shape check does not count as a catch.
4. **Phase 2 — Build Layer 2 Validator & Print Contracts in `tests/testthat-v2/`**
   - Mechanically generate the structured `(code, severity, line)` tables from the Phase -1 snapshot, review by hand, add 1 `expect_snapshot()` per diagnostic `code` + message property checks + multi-rule sorted `(code, line)` fixtures + `test-print-methods.R`.
   - **Validator fault-injection gate:** inject and confirm `v2` catches each, naming the catching case: `robots_validate_full()` stopping at the default work budget; confident whole-document advice emitted after a cut or a stopped search. A punctuation-only change to a diagnostic message must fail only that code's `expect_snapshot()`.
5. **Phase 3 — Build Remaining Layer 2 Contracts in `tests/testthat-v2/`**
   - Implement bindings, dispatch, contracts (`v1`/`v2`/`as_legacy_*`), presets, fetch/wire/SSRF/redirects/content-type/cache-retry, `robots_compare_*`, `test-adversarial-limits.R`, and port the 7 kept files cleanly without `fp` suffixes.
   - **Layer 2 fault-injection gate:** as in Phase 1, inject and confirm `v2` catches each, naming the catching case: rows of a mixed valid/invalid batch swapped or dropped; `Authorization` or `Cookie` forwarded across a redirect (caught on the loopback wire, not by fake fields). The validator faults and the snapshot rule are Phase 2's.
6. **Phase 4 — Soak & Flip-the-Switch Cutover**
   - **Coverage gate:** Run `covr` on `ROBOTSTXTR_TEST_SUITE=v2` alone; verify per-function coverage matches or exceeds the Phase -1 baseline (within agreed tolerance) and the migration ledger is 100% accounted for.
   - **Shadow soak:** Run `ROBOTSTXTR_TEST_SUITE=both` in `.fleet-ci/gate` / CI across 1–2 real feature or maintenance slices; confirm `v2` catches every real behavioral change without false-positive prose breaks. Per the fleet gate constraints in "The Switch", this needs the default changed for the soak (the gate passes no host variable), and the legacy summary and skip list must be read on their own, since the gate's verdict sees only the last ones.
   - **Flip the switch (1 atomic PR):**
     1. Remove legacy `tests/testthat/` files.
     2. `git mv tests/testthat-v2 tests/testthat` (keeping `tests/spec/` intact as the portable compliance artifact).
     3. Simplify `tests/testthat.R` back to standard `testthat::test_check("robotstxtr")` and flip the ratchet linter to blocking everywhere.
     4. Run `.fleet-ci/gate auto` and verify green.

---

## 7. Follow-Up Scope: Sibling Repositories

Once `tests/spec/compliance.jsonl` is live and `robotstxtr` has flipped the switch, a smaller follow-up audit applies cleanly to:
- **`robotstxt-cpp-bing`** (55 C++ test files, 17,067 lines) — consume `compliance.jsonl` directly or cross-check alignment and trim redundant replay overlap.
- **`robotstxtyandex`** (21 C++ test files / 5,150 lines + 31 Python `tools/test_*.py` files / 6,955 lines) — audit the 31 Python meta-tests (`test_markdown_links.py`, `test_paper_table_freshness.py`, `test_spec_contract.py`, `test_release_must_audit.py`) for the same doc/prose-policing pattern.
