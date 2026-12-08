# tests/spec

The language-agnostic compliance suite: the cases every engine is held to,
stored as data any language can read rather than as R code. Three files are
to come here: `schema.json`, the JSON Schema each case line is validated
against; `compliance.jsonl`, one JSON case per line, each carrying the
expected decision per engine and the normative source it rests on (an RFC
clause, a vendor's documentation or a dated live probe); and
`corpus-index.json`, which pins the SHA-256 and case count of the vendored
Bing and Yandex corpora under `inst/`. Two thin R runners in
`tests/testthat-v2/`, `test-spec-compliance.R` and
`test-spec-vendor-corpora.R`, will read them. R CMD check runs them only
when `ROBOTSTXTR_TEST_SUITE` is `v2` or `both` (see `tests/testthat.R`).
