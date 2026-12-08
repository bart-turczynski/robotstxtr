# tests/spec

The language-agnostic compliance suite: the cases every engine is held to,
stored as data any language can read rather than as R code.

- `schema.json`: the JSON Schema (draft 2020-12, `spec_version` 1.0) each
  case line is validated against. Its `description` says how a case is run:
  which engines take `user_agent` and `normalization`, and how the
  `{loopback}` placeholder of a fetched case is filled.
- `compliance.jsonl`: one JSON case per line. Each carries the body (as hex
  bytes, `body_hex`, or as a size generator, `body_gen`), the target URL,
  the product token, the divergence families it guards, and per engine the
  expected decision, the published reason behind it, and the normative
  source it rests on (an RFC clause, a vendor's documentation, a vendor
  tester observation or a dated live probe). An engine left out is not
  applicable to the case; an expectation is never taken from running the
  engine. A fetched or cut case may set `max_bytes`, the ceiling
  `robots_evaluate_url_v1()` is fetched with (its default, 524,288 bytes,
  when absent). A case at 512,000 still runs that function, not
  `allowed_by_robots_url()`, whose own 512,000-byte window stays a Layer 2
  test. A fetched case may set `http_status`, the status the loopback
  server answers with (200 when absent; a 3xx redirects to a new path on
  every request, so the fetch runs out of hops, and only the 3xx values the
  fetcher follows, 301, 302, 303, 307 and 308, are allowed). The runner
  refuses either field anywhere else.
- `corpus-index.json`: the SHA-256 and record count of the vendored Bing
  and Yandex corpora under `inst/`, which stay in their upstream schemas.

Two thin R runners in `tests/testthat-v2/` read them:
`test-spec-compliance.R` validates every case and runs it through the
public entry points, and `test-spec-vendor-corpora.R` checks the corpus pins
and replays each corpus once. R CMD check runs them only when
`ROBOTSTXTR_TEST_SUITE` is `v2` or `both` (see `tests/testthat.R`).
