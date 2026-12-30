# Architecture

The map of how `robotstxtr` is built: the layers a call passes through and
where each responsibility lives. [AGENTS.md](AGENTS.md) holds the agent
rules and [CONTRIBUTING.md](CONTRIBUTING.md) the working ones; the specs
and release audits behind the design live in
[`design/`](design/), starting with
[the engine-aware contract](design/engine-contract-v1.md) and
[the engine profiles](design/engine-profiles.md).

## What the package is

`robotstxtr` answers "may this crawler fetch this URL?" from a `robots.txt`
document. The answer comes from vendored C++ matchers, never from an R
reimplementation: Google's open-source matcher for the Google backend, and
bounded Bing and Yandex compatibility profiles behind the engine-aware facade.

## Layers

| Layer | Files | What it does |
|---|---|---|
| Public entry points | `R/allowed_by_robots_text.R`, `R/allowed_by_robots_url.R` | The Google-matcher API: match supplied text, or fetch then match. |
| Engine-aware facade | `R/engine-contract-v1.R`, `R/resolve-matcher-profile-v1.R`, `R/match-bing-v1.R`, `R/match-yandex-v1.R`, `R/yandex-checked-batch.R`, `R/text-encoding.R` | `robots_evaluate_*_v1()`: keeps fetch evidence, per-engine status policy, product token and matcher backend separate, and returns an explicit non-decision when a backend or policy is unavailable. |
| Acquisition | `R/robots_fetch.R`, `R/robots_compare_fetches.R`, `R/fetch-settings.R`, `R/acquire-batch.R`, `R/acquire.R`, `R/acquire-map.R`, `R/redirect-reach.R`, `R/fetch-policy.R`, `R/robots_origin.R`, `R/body-decode.R`, `R/content-check.R` | One fetch per origin under a deterministic, conservative policy. Origins come from `rurl`. There are two opt-in exceptions. `robots_compare_fetches()` is an audit that repeats fetches for caller-chosen variants under a request budget that `acquire_robots()` checks before every request, redirect hops included. `destination_robots = TRUE` on `robots_fetch()`, `robots_validate_url()` and `allowed_by_robots_url()` adds at most one `acquire_robots()` read per distinct cross-site redirect destination's `/robots.txt`, reusing only one the call already fetched as an origin (any other is read fresh, even when an origin's chain passed through it), never followed up in turn, and reported apart from the origin it never governs. `R/acquire.R` is the only place `ssrfr`'s guard runs (`R/fetch-policy.R` calls `ssrfr` only to validate arguments): it builds the policy, runs the prepare/fetch hop loop with robotstxtr's redirect rules, and translates ssrfr's refusal codes and failure causes into robotstxtr's published outcomes through the tables in `R/acquire-map.R` (design/engine-profiles.md §2). |
| Document contents | `R/robots_parse_text.R`, `R/parse-inventory-v1.R` | `robots_parse_text()`: lists the groups, rules, Sitemap lines, `Crawl-delay` values and other lines of one robots.txt, as the `google`, `bing` or `yandex` reader reads them. Every row comes from the parse inventory; it has no parser of its own. |
| Document comparison | `R/robots_compare_documents.R`, `R/parse-inventory-v1.R` | `robots_compare_documents()`: compares robots.txt documents the caller holds or names, by bytes, per-reader decisions and rules, each reader evaluating once per evaluation key, in one batch per reader. URL rows go through `robots_compare_fetches()` only when `max_requests > 0`. Rules come from the parse inventory, which keeps raw rule bytes beside the matched value: Google's view for the `google`, `chatgpt`, `claude` and `gemini` readers, each core's own for `bing` and `yandex`; `rfc9309`, with no inventory, reads `not_available` (design/document-comparison.md). |
| Google body reading | `R/google-body.R` | What Google's parser and matcher take from a robots.txt body: the 512,000-byte window, lines, field names and values, agent tokens and groups. The matchers take the cut body from it; the parse inventory, agent inspection and the validator read `google_body_reading()`, which returns only the lines Google reads unless asked for all. How Bing, Yandex and RFC 9309 read a body is not here. |
| Reader views | `R/reader-views.R` | How Bing's, Yandex's and the RFC 9309 parser each read and group a robots.txt body, for the validator: `engine_views()` parses the body once per view and only when asked. The document comparison and the parse inventory do not use it. |
| Validation | `R/robots_validate.R`, `R/validation-stages.R`, `R/validation-checks.R`, `R/validation-helpers.R` | Document syntax and structure diagnostics, separate from URL decisions. `R/validation-stages.R` holds the stages one document goes through, in the order they add rows. `R/validation-checks.R` holds the list of group and rule checks, in reporting order, each with its codes, what it does on a body cut at `max_bytes` and, where it has a work budget, its stop message, and the one runner that decides whether a check runs and reports what it found. `R/validation-helpers.R` holds the helpers the other validator files share. |
| Results | `R/robots_decisions.R`, `R/robots_body.R`, `R/correlate_matches.R` | The typed, vectorized result objects and per-rule match metadata. |
| Native bindings | `src/*_binding.cpp`, `src/cpp11.cpp` (generated) | This package's cpp11 shims over the vendored matchers. |
| Vendored code | `src/robots.{cc,h}`, `src/reporting_robots.{cc,h}`, `src/vendor/` | Upstream snapshots, kept byte-for-byte; provenance in `inst/PROVENANCE`, `inst/vendor/` manifests and `THIRD_PARTY_NOTICES.md`. |

## Invariants

- Vendored trees stay identical to their pinned upstream. The
  vendor-fidelity checks, `dev/verify-yandex-vendor.R` and
  `dev/verify-bing-vendor.R`, check them against their manifests in the local
  gate's full tier (`.fleet-ci.yml`), and the hygiene hooks never rewrite them.
- Tests, examples and vignettes make no live network request: fetches go
  through a fake at the ssrfr boundary (`tests/testthat/helper-fake-ssrfr.R`),
  a loopback server, or are refused before any request.
- `ssrfr`'s guard runs only in `R/acquire.R` (`R/fetch-policy.R` calls
  `ssrfr` only to validate arguments), and nothing in `R/` makes an HTTP
  request any other way.
- Conformance corpora under `inst/bing-corpus/` and `inst/yandex-corpus/` are
  byte-exact fixtures, regenerated only by `dev/gen-*-corpus.R`.
- `man/` and `NAMESPACE` are generated from roxygen in `R/`.
- `scripts/check-docs-drift.R` is rseo's script, vendored byte for byte, so a
  fix goes into rseo's copy and is copied here, never edited in place.
