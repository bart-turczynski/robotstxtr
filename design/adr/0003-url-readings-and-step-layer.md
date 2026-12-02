---
status: proposed
date: 2026-12-02
tracking: ROBO-wutugtnc
extends: ADR 0002
---

# ADR 0003: Which URL reading each stage uses, and the per-reader URL step layer

Status: proposed, for the maintainer's review. It sets policy and builds nothing: no R code
changes with this file. The implementation waits in ROBO-kcyfplaz, ROBO-omdhzehf,
ROBO-polznjqh, ROBO-spssfbdo and ROBO-ujuviczh. Code claims were checked against origin/main
c0910a3 and against the rurl source at 36c88e5 (3.1.0.9000, its main branch), with its v3.0.1
and v3.1.0 tags where a version matters.

It extends [ADR 0002](0002-evaluator-url-preprocessing.md), whose `url_normalization` modes and
agent steps become the first entries of the step catalog in section 3.

robotstxtr, ssrfr and rurl each read URLs, with different standards, and until now nothing
written down explained the split. Section 2 states which reading each stage uses and why.
Section 3 specifies the step layer the owner asked for on 2026-12-02.

## 1. Decisions this note follows

- **One step layer, in robotstxtr** (owner, 2026-12-02, ROBO-zbqwvoyb decision 2, widened). URL
  handling before matching becomes one user-overridable step layer. A single catalog holds the
  steps; each reader has a default step list that replicates the observed vendor surface, each
  step labeled with its evidence and the surface it copies; a user may override the list for any
  reader; and the result names each step that changed the URL. It is not in the sibling parser
  libraries: robotstxtyandex and robotstxt-cpp-bing compare the URL as written and document that
  the caller passes it already escaped, as Google's caller contract does (`src/robots.h`: "'url'
  must be %-encoded according to RFC3986.").
- **rurl first** (owner, 2026-12-02, binding on this draft). Every step and every reader default
  is mapped first onto the closest `rurl` combination: a `url_profile()` bundle (`browser`,
  `whatwg`, `rfc-syntax`, `seo`, alias `canonical`), its knobs, and `url_standard`. That
  combination is used as is where it matches. A robotstxtr-side step is added only where none
  exists, and each such gap is listed (section 6). Where a needed behavior fits neither rurl nor
  robotstxtr, the note says where it lives. The gap list is long enough to propose a rurl
  "replica" layer (section 6).
- **Evidence labels** are those of
  [design/target-encoding-matrix.md](../target-encoding-matrix.md), "Evidence labels" and
  "Channel labels": OBSERVED qualified by channel (tester, submitted or served; edge log),
  TESTED, INFERRED, and "not yet observed (crawler)". Nothing here is newly measured.

## 2. The readings today, per stage

| Stage | Functions | Reading | Why |
|---|---|---|---|
| Robots.txt origin key | `robots_origin()`, `destination_origin()`, `redirect_url_parts()` | `rurl::safe_parse_url(url, host_encoding = "idna")` with no `url_standard`, that is rurl's default reading, then `robots_host_fold()` | RFC 3986 §3.2.2 asks for an IDNA transform of a registered name before lookup; Google documents that "IDNs are equivalent to their punycode versions" |
| Matcher path | `preprocess_matcher_url_v1()`, value set `engine_url_normalizations_v1()` | `"rfc3986"` (default; local `remove_dot_segments_v1()`), `"whatwg"` (`rurl::serialize_url(v, standard = "whatwg")` in `whatwg_serialize_v1()`) or `"none"` | RFC 9309 §2.2.2 and the ADR 0002 client survey; Google's `GetPathParamsQuery()` never parses the host, it takes the path from the URL string |
| Agent reader steps | `agent_matcher_url_v1()`, steps from `agent_url_steps_v1()`, lists from `agent_preset_url_steps_v1()` | local byte operations, never through rurl (ADR 0002 §8) | the readers' own edge-log observations |
| Redirect hops | `acquire_location_target()` | `rurl::resolve_url(location, base, url_standard = "whatwg", output = "serialized")`, for the hop log; ssrfr decides the hops | ssrfr is an SSRF guard and has to read URLs as browsers and HTTP clients do |
| Validator: Sitemap values | `sitemap_parse_batch()` (`rurl::safe_parse_urls()`), `sitemap_value_diagnostic()` (`rurl::safe_parse_url()`), after the byte check `sitemap_value_precheck()` | rurl's default reading, `host_encoding = "idna"` | the same reading as the origin key, so a Sitemap host compares with it |
| Validator: full-URL rules | `rule_full_url_message()` | the local splitter `url_split_rfc3986_v1()`, then `destination_origin()` on the scheme and authority | the origin is normalized as the fetch's is, so a root dot is no other origin |
| Validator: redirect site | `redirect_site_key()` | `rurl::get_domain()` (Public Suffix List) | one site per registrable domain |

The origin key's host is folded in `robots_host_fold()` (ROBO-lpsmbnmp): a non-ASCII host is read
again with `host_encoding = "keep"`, mapped with UTS #46 through punycoder `host_normalize()` with
the WHATWG URL Standard's flags (no STD3 rules, no hyphen check, no DNS length check), and refused
when the mapped host holds a WHATWG forbidden domain code point. Only the host is folded. Its
comment says so: "the URL parse is rurl's default, with no `url_standard`, exactly as before".
`robots_fetch()`'s documentation agrees: "ASCII hosts are only lower-cased, and the URL itself is
parsed as before".

The Sitemap host checks of ROBO-xhoqzawz and ROBO-wcsehuey use rurl directly, as the Sitemap rows
above do. They are a validator reading of a host, not a matcher target, so the step layer of
section 3 does not apply to them.

### The known parse differential

For `https://evil.com\@good.com/x`:

| Reader | Host | Source |
|---|---|---|
| rurl's default (legacy) reading, as robotstxtr uses it today | `good.com` | pinned (see below) |
| WHATWG (ssrfr, `"whatwg"`, browsers) | `evil.com`: `\` is a path separator for a special scheme | ADR 0002 §6; WHATWG URL Standard |
| curl | `good.com` | claim from the ticket, not run here |
| RFC 3986 (rurl `url_standard = "rfc3986"`) | refused: `\` is not allowed in a URI | claim from the ticket, not run here |

The tripwire is the test "the URL parse stays rurl's default reading" in
`tests/testthat/test-origin-case-fold-lpsmbnmp.R`. It pins `robots_origin()` of that URL to
`https://good.com/robots.txt` and `redirect_url_parts()$host` to `good.com`, and pins
`http://127.1/x` and `https:\\example.com\x` as `NA` (`robots_origin()`) and `NULL`
(`redirect_url_parts()`).

The differential does not reach a fetch: ssrfr refuses "a URL whose host the two URL parsers read
differently" as `ssrf_blocked` (`robots_fetch()` documentation). It can still reach a key that is
never fetched, such as an origin built by `robots_evaluate_text_v1()` grouping or a validator row.

### Limits the maintainer accepts

Robots.txt files are public, so localhost and internal-IP edge cases (`127.1`, a dotted metadata
variant) rank low: ssrfr guards the fetch, and a wrong key on such a host costs little. Unicode
domains matter: a non-ASCII host must key the same in every spelling that UTS #46 maps alike.

## 3. The step catalog

A step is a named, pure transform of the matcher URL's bytes, with a note label used when it
changes the URL. The catalog fixes the order the steps run in. A reader's default is a list of
catalog names. The first rows exist today, as the `url_normalization` modes and as
`agent_url_steps_v1()`.

The rurl mapping, rurl first: for each step, the closest rurl combination, used as is where it
matches, and otherwise listed as a gap.

| Step | Used by (default) | Closest rurl | Verdict |
|---|---|---|---|
| `whatwg_serialize` | `url_normalization = "whatwg"` | `serialize_url(standard = "whatwg")`, which resolves rurl's `whatwg` profile bundle | rurl as is (already used, in `whatwg_serialize_v1()`) |
| `remove_dot_segments` (literal `.` and `..` only) | `url_normalization = "rfc3986"`, the default; so `bing` and `yandex` | `url_standard = "rfc3986"` with `path_normalization = "dot_segments"` (`url_profile("rfc-syntax", path_normalization = "dot_segments")`) | gap: rurl's `rfc3986` reading also decodes an unreserved `%2E` and folds escape case, and rejects raw non-ASCII and other invalid input (ADR 0002 §2; rurl `RURL-pntbujzc`), so it fails rows robotstxtr evaluates; the local `remove_dot_segments_v1()` stays |
| `uppercase_escapes` | `claude`, `chatgpt`; proposed for `yandex` (ROBO-polznjqh) | `url_standard = "rfc3986"`, `path_encoding = "keep"` uppercases escape hex but also decodes unreserved triplets; `query_handling = "keep"` re-encodes the whole query | gap: no knob changes hex case only |
| `escape_high_bytes` (each byte at or above `0x80` as upper-case `%HH`, nothing else) | `google` opt-in (ROBO-kcyfplaz); proposed for `yandex` | `path_encoding = "encode"`: under `whatwg` it also escapes space, `"`, `<`, `>`, `` ` ``, `{` and `}`; under `rfc3986` every byte outside `pchar` | gap: a narrower set is needed; the closest is `encode` under `whatwg` |
| `strip_trailing_slash` (one `/`, non-root path, only with no query or fragment) | `claude` | `trailing_slash_handling = "strip"`: shapes `clean_url` only, applies whatever the query, and `clean_url` drops the query by default (`query_handling = "drop"`) | gap: condition and output form differ |
| `encode_query_slash` (`/` in the query as `%2F`) | `claude` | none: `query_handling` has no per-byte encoding | gap |
| `collapse_slashes` | none today | `path_normalization = "collapse_slashes"` | rurl as is, if a reader ever needs it; not measured |

Two more rows concern the origin key, not the matcher URL:

| Behavior | Used by | Closest rurl | Verdict |
|---|---|---|---|
| Host fold (UTS #46 mapping, forbidden code points) | origin key | on rurl main, `url_standard = "whatwg"` with `host_encoding = "idna"` (the WHATWG host parser maps with UTS #46) | gap today, filled by punycoder in `robots_host_fold()`; closes with section 7 |
| Empty authority (`https:///h/p`) | origin key (ROBO-ujuviczh); Sitemap values | rurl reads the host from the path (as `sitemap_value_precheck()` notes) | gap: robotstxtr byte precheck |

Every rurl knob and value named above is in rurl's `R/parse.R` on main (`.profile_knob_choices`
and the `.opt_*` vectors), except `path_encoding`, which is a parse argument (`.opt_path_encoding`)
and not a profile knob. The same knobs, values and four bundles exist at v3.0.1, robotstxtr's
floor (`rurl (>= 3.0.1)`).
