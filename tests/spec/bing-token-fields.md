# Bing field spellings

Discover `bing-token-fields` by the stem of
[families/bing-token-fields.json](families/bing-token-fields.json).
The [offline replay](README.md) functions `load(spec, stem)`, `compare` and
`render` work without a registry. Each variant names one field and one
product token, with reader `bing`. For example, `dissallow-adidxbot` has
a named group and no recognized access rule. The wildcard fallback never
enters the comparison.

Run from the checkout with Python 3.9+, jsonlite and testthat (>= 3.3.0).
The example loads the current R source with pkgload.

```sh
mkdir -p tmp
python3 tools/replay.py --family bing-token-fields render
python3 tools/replay.py --family bing-token-fields requests > tmp/bing-requests.jsonl
Rscript --vanilla -e 'pkgload::load_all(quiet = TRUE, helpers = FALSE)' -e 'source("tests/spec/adapter.R")' -e 'replay_main()' < tmp/bing-requests.jsonl > tmp/bing-actual.jsonl
python3 tools/replay.py --family bing-token-fields --scope decision verify < tmp/bing-actual.jsonl
python3 tools/replay.py --family bing-token-fields --scope explanation verify < tmp/bing-actual.jsonl
python3 -B tools/test_bing_fields.py -v < tmp/bing-actual.jsonl
```

## Family and adapter contract

An inline `document` supplies the input named by `input` in place of a
compliance row. The SHA-256 covers its unedited bytes. A variant's
`field` replaces only the name in the final LF-terminated `Disallow: /x`
line with `Disallow`, `Disalow` or `Dissallow`. Its `token` overrides the
document's product token. The request wire format stays unchanged.

A profile with `token_inventory: true` requires three extra explanation
fields alongside `groups`. All come from the requested token's view.

* `reading` is the effective spelling policy, one of `bingbot`, `adidxbot`
  or `canonical`. It can differ even when the groups agree.
* `selected` lists the one-based starting lines of selected groups.
* `rules` lists recognized access rules in file order as triples of line
  number, directive type and hex-encoded raw value bytes. For example,
  `[4,"disallow","2f78"]` represents a prohibition on `/x` on line 4.
  An empty list means no recognized rules. The winner is a separate
  assertion and must be explicit null on a default allow.

The R adapter uses the package test environment for the native token
inventory. Without testthat the original public Bingbot view remains
available for the pilot, and other Bing inventories are unsupported.
Unsupported or missing inventory fails this family's explanation check.
The decision check needs only version, ID and verdict.

The evidence notes distinguish local controls from tester support for
specific field spellings. All group, rule and winner assertions are local.
