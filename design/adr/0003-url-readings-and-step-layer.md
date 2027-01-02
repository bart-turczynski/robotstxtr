---
status: accepted
date: 2026-12-02
accepted: 2026-12-03
amended: 2026-12-03 (section 9, the owner's decisions; section 5 built, ROBO-kcyfplaz); 2026-12-03 (section 9, escape families in disagreement_clients, ROBO-omdhzehf); 2026-12-04 (section 9, an empty authority refused, ROBO-ujuviczh); 2026-12-07 (section 9, ChatGPT-User escape case observed in the request, ROBO-tfvxuyke); 2026-12-16 (section 9, a redirect to an empty authority not followed, ROBO-mqsxyqkl); 2026-12-31 (section 9, the escapes in a path under the agent readers, #246); 2027-01-01 (section 9, the query under the agent readers, #251)
tracking: ROBO-wutugtnc
extends: ADR 0002
---

# ADR 0003: Which URL reading each stage uses, and the per-reader URL step layer

Status: accepted with changes on 2026-12-03 (section 9). Section 5's override API and
`escape_high_bytes` are built, as experimental, in ROBO-kcyfplaz. As first written it set
policy and built nothing: no R code changed with this file. The rest of the implementation
waits in ROBO-omdhzehf, ROBO-polznjqh, ROBO-spssfbdo and ROBO-ujuviczh. The sections below
keep their first wording, apart from the status lines of sections 5 and 6; section 9 records
what changed. Code claims were checked against origin/main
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
| Robots.txt origin key | `robots_origin()`, `destination_origin()`, `redirect_url_parts()` | `rurl::safe_parse_urls(site, host_encoding = "idna", url_standard = "whatwg")` on the scheme and authority alone (#121), then `robots_host_fold()` (ROBO-bbnrfsky; section 9) | RFC 3986 §3.2.2 asks for an IDNA transform of a registered name before lookup; Google documents that "IDNs are equivalent to their punycode versions" |
| Matcher path | `preprocess_matcher_url_v1()`, value set `engine_url_normalizations_v1()` | `"rfc3986"` (default; local `remove_dot_segments_v1()`), `"whatwg"` (`rurl::serialize_url(v, standard = "whatwg")` in `whatwg_serialize_v1()`) or `"none"` | RFC 9309 §2.2.2 and the ADR 0002 client survey; Google's `GetPathParamsQuery()` never parses the host, it takes the path from the URL string |
| Agent reader steps | `agent_matcher_url_v1()`, steps from `agent_url_steps_v1()`, lists from `agent_preset_url_steps_v1()` | local byte operations, never through rurl (ADR 0002 §8) | the readers' own edge-log observations |
| Redirect hops | `acquire_location_target()` | `rurl::resolve_url(location, base, url_standard = "whatwg", output = "serialized")`, for the hop log; ssrfr decides the hops | ssrfr is an SSRF guard and has to read URLs as browsers and HTTP clients do |
| Validator: Sitemap values | `sitemap_parse_batch()` (`rurl::safe_parse_urls()`), `sitemap_value_diagnostic()` (`rurl::safe_parse_url()`), after the byte check `sitemap_value_precheck()` | `url_standard = "whatwg"`, `host_encoding = "idna"`, on both paths | the origin key's parse, with no host fold; switched with it (section 7) |
| Validator: full-URL rules | `rule_full_url_message()`, `rule_full_url_site()` | the local splitter `url_split_rfc3986_v1()`, then `destination_origin()` on the scheme and authority, once for each spelling in one pass over a file | the origin is normalized as the fetch's is, so a root dot is no other origin |
| Validator: redirect site | `redirect_site_key()` | `rurl::get_domain()` (Public Suffix List) | one site per registrable domain |

The origin key's host is folded in `robots_host_fold()` (ROBO-lpsmbnmp): a non-ASCII host is read
again with `host_encoding = "keep"`, mapped with UTS #46 through punycoder `host_normalize()` with
the WHATWG URL Standard's flags (no STD3 rules, no hyphen check, no DNS length check), and refused
when the mapped host holds a WHATWG forbidden domain code point. Only the host is folded, and its
second parse names `url_standard = "whatwg"` too. `robots_fetch()`'s documentation says the URL
itself "is read as the WHATWG URL Standard reads it". Until ROBO-bbnrfsky every call here named
no `url_standard`, so it took rurl's unnamed legacy reading (section 7).

The Sitemap host checks of ROBO-xhoqzawz and ROBO-wcsehuey use rurl directly, as the Sitemap rows
above do. They are a validator reading of a host, not a matcher target, so the step layer of
section 3 does not apply to them.

### The known parse differential

For `https://evil.com\@good.com/x`:

| Reader | Host | Source |
|---|---|---|
| rurl's legacy reading, as robotstxtr used it until ROBO-bbnrfsky | `good.com` | the former tripwire |
| WHATWG (robotstxtr since ROBO-bbnrfsky, ssrfr, `"whatwg"`, browsers) | `evil.com`: `\` is a path separator for a special scheme | pinned (see below); ADR 0002 §6; WHATWG URL Standard |
| curl | `good.com` | claim from the ticket, not run here |
| RFC 3986 (rurl `url_standard = "rfc3986"`) | refused: `\` is not allowed in a URI | claim from the ticket, not run here |

The tripwire was the test "the URL parse is the WHATWG URL Standard's", retired on 2026-12-11
with the old suite. `tests/testthat/test-robots-origin-vector.R` holds its `robots_origin()`
values for a raw `\` before an `@` and for `127.1`, and since #222 the `redirect_url_parts()`
values too. It pinned `robots_origin()` of that URL to NA
(the raw `\` splits it from the matcher's path, section 9) and `redirect_url_parts()$host` to
`evil.com`, `http://127.1/x` to
`http://127.0.0.1/robots.txt` and `127.0.0.1`, and `redirect_url_parts()$host` of
`https:\\example.com\x` to `example.com` (`robots_origin()` still refuses it at its `^https?://`
guard). Each value is the same on rurl 3.1.0 and on rurl's main branch. The test after it, "every
rurl URL parse in R/ names its URL standard", walked the package's functions and failed on any
`safe_parse_url()` or `safe_parse_urls()` call without `url_standard`, so a change to rurl's
default could not move these readings on any rurl version. It was retired too. Since #222
the gate has it again, as `scripts/check-url-standard.R`, for every rurl function with that argument.

Before ROBO-bbnrfsky the differential split the origin key from the fetch, and ssrfr refused such a
URL as `ssrf_blocked` ("a URL whose host the two URL parsers read differently", `robots_fetch()`
documentation). The origin key now reads the host as ssrfr's WHATWG parse does.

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
| `remove_dot_segments` (the `"rfc3986"` mode as it is today: split per RFC 3986 Appendix B, literal `.` and `..` segments removed, then rebuilt without userinfo and without the fragment, ADR 0002 §4) | `url_normalization = "rfc3986"`, the default; so `google`, `bing`, `yandex` and `rfc9309` | `url_standard = "rfc3986"` with `path_normalization = "dot_segments"` (`url_profile("rfc-syntax", path_normalization = "dot_segments")`) | gap: rurl's `rfc3986` reading also decodes an unreserved `%2E` and folds escape case, and rejects raw non-ASCII and other invalid input (ADR 0002 §2; rurl `RURL-pntbujzc`), so it fails rows robotstxtr evaluates; the local `remove_dot_segments_v1()` stays |
| `uppercase_escapes` | `claude`, `chatgpt`; proposed for `yandex` (ROBO-polznjqh) | `url_standard = "rfc3986"`, `path_encoding = "keep"` uppercases escape hex but also decodes unreserved triplets; `query_handling = "keep"` re-encodes the whole query | gap: no knob changes hex case only |
| `escape_high_bytes` (each byte at or above `0x80` as upper-case `%HH`, nothing else) | `google` opt-in (ROBO-kcyfplaz); proposed for `yandex` | `path_encoding = "encode"`: under `whatwg` it also escapes space, `"`, `<`, `>`, `` ` ``, `{` and `}`; under `rfc3986` every byte outside `pchar` | gap: a narrower set is needed; the closest is `encode` under `whatwg` |
| `strip_trailing_slash` (one `/`, non-root path, only with no query or fragment) | `claude` | `trailing_slash_handling = "strip"`: shapes `clean_url` only, applies whatever the query, and `clean_url` drops the query by default (`query_handling = "drop"`) | gap: condition and output form differ |
| `encode_query_slash` (`/` in the query as `%2F`) | `claude` | none: `query_handling` has no per-byte encoding | gap |
| `collapse_slashes` | none today | `path_normalization = "collapse_slashes"` | rurl as is, if a reader ever needs it; not measured |

Two more rows concern the origin key, not the matcher URL:

| Behavior | Used by | Closest rurl | Verdict |
|---|---|---|---|
| Host fold (UTS #46 mapping, forbidden code points) | origin key | on rurl main, `url_standard = "whatwg"` with `host_encoding = "idna"` (the WHATWG host parser maps with UTS #46) | gap today, filled by punycoder in `robots_host_fold()`; closes if section 7's recommendation is taken |
| Empty authority (`https:///h/p`) | origin key (ROBO-ujuviczh); Sitemap values | rurl reads the host from the path (as `sitemap_value_precheck()` notes) | gap: robotstxtr byte precheck |

Every rurl knob and value named above is in rurl's `R/parse.R` on main (`.profile_knob_choices`
and the `.opt_*` vectors), except `path_encoding`, which is a parse argument (`.opt_path_encoding`)
and not a profile knob. The same knobs, values and four bundles exist at v3.0.1, robotstxtr's
floor (`rurl (>= 3.0.1)`).

### Order

The catalog fixes the order, never the caller: `whatwg_serialize`, `remove_dot_segments`,
`collapse_slashes`, `escape_high_bytes`, `uppercase_escapes`, `strip_trailing_slash`,
`encode_query_slash`. The last three keep the order `agent_matcher_url_v1()` runs them in today.
`remove_dot_segments` goes before any escaping, so no escape a later step writes is read as a
dot; it removes literal segments only and leaves `%2e` as written. `whatwg_serialize` is
different: it already removes dot segments, `%2e` ones included (target-encoding-matrix.md, d3:
`/d/%2e%2e/k/x` gives `/k/x`; ADR 0002 §6), so `remove_dot_segments` after it changes nothing.

Because `remove_dot_segments` rebuilds the URL, it also drops the fragment, and the fragment is
one of the conditions `strip_trailing_slash` checks. With both in one list, `https://h/a/#f`
would read as `https://h/a`. No reader combines the two today and the case is unmeasured.

Each step keeps the invalid-input rules it has today: ADR 0002 §3 records why a URL is not a valid
RFC 3986 URI and evaluates it anyway, §4's `//` guard leaves a URL as given rather than create an
authority, and §6 evaluates a URL rurl cannot parse as given. No step other than
`whatwg_serialize` reads an escaped byte as the character it encodes; that one reads a `%2e`
segment as a dot, as the WHATWG URL Standard does.

## 4. Per-reader defaults

Each default replicates one surface. The table names the surface, its channel label and the
record it rests on. Nothing here is new evidence.

| Reader | Default steps | Surface copied | Evidence | Record |
|---|---|---|---|---|
| `google` | `remove_dot_segments` (today's `"rfc3986"` default); `escape_high_bytes` opt-in only | none: no Google crawler has been observed on a URL form | `remove_dot_segments`: client survey, not Google. `escape_high_bytes`: INFERRED from `MaybeEscapePattern` and the `src/robots.h` caller contract | ADR 0002 client survey; target-encoding-matrix.md "Proposal for the maintainer", Google bullet; ROBO-kcyfplaz; crawler: not yet observed (ROBO-oxfpgdrx) |
| `bing` | `remove_dot_segments` (today's default) | Bing Webmaster robots.txt Tester | `remove_dot_segments`: inherited `"rfc3986"` default (client survey), untested on the tester (BING-mabpuxza). No added step: OBSERVED (tester, submitted) B3, no target escaping, no escape-case fold | target-encoding-matrix.md "Per-reader target handling" and "Proposal", Bing bullet; crawler: not yet observed |
| `yandex` | `remove_dot_segments`, `escape_high_bytes`, `uppercase_escapes` (proposed; today `remove_dot_segments` only) | Yandex Webmaster robots.txt analysis | `remove_dot_segments`: inherited `"rfc3986"` default (client survey), untested on the tester (YDX-vakiowhn). `escape_high_bytes`: OBSERVED (tester, submitted) Y4, a raw target escaped in upper case. `uppercase_escapes`: OBSERVED (tester, submitted) Y7, the target's escapes upper-cased (r8 INFERRED from Y7) | target-encoding-matrix.md, "Divergences and where they go" item 3; ROBO-polznjqh, ROBO-spssfbdo; crawler: not yet observed |
| `claude` | `uppercase_escapes`, `strip_trailing_slash`, `encode_query_slash` (today) | Claude-User on the Claude API `web_fetch` tool | OBSERVED (edge log, agent-view probe), 2026-11-26, each step | ADR 0002 §8; `agent_preset_behaviors_v1()`; target-encoding-matrix.md "The cases" |
| `chatgpt` | `uppercase_escapes` (today) | ChatGPT-User on the OpenAI Responses API `web_search` tool | INFERRED, 2026-11-26, from one verdict; the request was not seen. Its query `/` is OBSERVED kept (edge log) | ADR 0002 §8; target-encoding-matrix.md "The cases" |
| `rfc9309` | `remove_dot_segments` (today's `"rfc3986"` default; it reads `url_normalization` as given) | none: no matcher | inherited default only; no decision depends on it, since the backend is `capability_unavailable` in every mode | ADR 0002, Consequences; design/reader-token-model.md reader table |

A tester reading is the tester's, not the crawler's (target-encoding-matrix.md, "Evidence
labels"). A later version may change a default once crawler evidence arrives.

The `yandex` row supersedes the Yandex bullet of target-encoding-matrix.md's "Proposal for the
maintainer" ("target canonicalization in the backend, not the evaluator"). The owner decided on
2026-12-02 that URL handling lives in robotstxtr and not in the sibling parser libraries, which
compare the URL as written. ROBO-polznjqh's title ("upper-case the target's escapes and compare the
rule as written") already reads that way: the evaluator canonicalizes the target, and the backend
compares the rule as written.

The `bing` row adds no step for the Live URL u-0080 reading (one cell, unreviewed;
target-encoding-matrix.md "Divergences and where they go" item 1). Which Bing surface the reader
models stays with ROBO-zbqwvoyb.

## 5. The override API and `url_normalization`

Built as experimental in ROBO-kcyfplaz, with the changes of section 9 (the
flag and the note under a recipe); the reader-default table below is not
built, and engine readers keep `url_normalization`. As drafted:

- **`url_normalization` is sugar for a step list.** `"rfc3986"` is `remove_dot_segments`,
  `"whatwg"` is `whatwg_serialize` and `"none"` is the empty list. The public argument, its three
  values and its `"rfc3986"` default stay as they are. `engine_url_normalizations_v1()` keeps
  publishing the value set.
- **A reader's default is a step list.** `agent_preset_url_steps_v1()` becomes the reader-default
  table for every reader, gaining a surface and an evidence column per step, from section 4.
  The contract keeps the `url_steps` column of the reader table (design/reader-token-model.md),
  but filling it for engine readers changes its documented meaning ("NA elsewhere, where
  `url_normalization` applies"), so the column's schema entry is revised with it.
- **Engine readers keep `url_normalization` exactly as today.** `google`, `bing`, `yandex` and
  `rfc9309` read it as given (design/engine-contract-v1.md "Readers"); it selects their step list
  through the sugar above. The refusal stays agent-only: `url_normalization` beside `claude` or
  `chatgpt` is still refused (`robotstxtr_reader_conflict`, `reader_arguments_v1()`), and so is
  `url_normalization` beside `url_steps`, on any reader. How the sugar combines with an engine
  reader whose default has more than one step, such as the proposed three-step `yandex` default,
  is open (section 8, point 6).
- **`url_steps = c(...)` on the v1 facades** replaces the reader's default list. Each name is
  validated against the catalog, an unknown name aborts, and the steps run in catalog order
  whatever order the caller gives. `url_steps = character()` means the URL as given.
- **The result names each step that changed the URL** in `url_preprocessing_note`, by its label,
  as `agent_matcher_url_v1()` does today. `matcher_url` keeps the URL the matcher read.

## 6. The gaps, and where each lives

Five step gaps and two origin-key gaps, from section 3:

| Gap | Kind | Lives now | Proposed home |
|---|---|---|---|
| `remove_dot_segments` on invalid input, without decoding `%2E` | standard-defined (RFC 3986 §5.2.4), tolerant input | robotstxtr, `remove_dot_segments_v1()` | rurl, if the replica layer gives a tolerant dot-only step; otherwise robotstxtr |
| `uppercase_escapes` (hex case only) | vendor observation | robotstxtr catalog | robotstxtr catalog |
| `escape_high_bytes` (bytes `>= 0x80` only) | vendor observation and Google's caller contract | robotstxtr catalog (ROBO-kcyfplaz, opt-in) | robotstxtr catalog |
| `strip_trailing_slash` (conditional, in the matcher URL) | vendor observation | robotstxtr catalog | robotstxtr catalog |
| `encode_query_slash` | vendor observation | robotstxtr catalog | robotstxtr catalog |
| Host fold (UTS #46, forbidden code points) | standard-defined (WHATWG host parsing) | robotstxtr, punycoder in `robots_host_fold()` | rurl, through `url_standard = "whatwg"`, if section 7's recommendation is taken |
| Empty authority (`https:///h/p`) | standard-defined (RFC 9110 §4.2: an http URI with an empty host is invalid) | robotstxtr byte precheck (`sitemap_value_precheck()`); ROBO-ujuviczh for the origin key | robotstxtr, re-checked under the reading section 7 settles on |

The rule: a vendor-replica step lives in robotstxtr's catalog, because it is a vendor observation
with an evidence label, not a standard. rurl hosts only standard-defined transforms, which is
where rurl's own scope ends ("perfect implementations of official parsers").

**Proposed: a rurl "replica" layer.** The list is long enough to propose a matcher-target profile
family in rurl that reproduces a named parser byte for byte, tolerant of invalid input, with a
label per step, so that a caller other than robotstxtr can read a URL as a named crawler does. It
is a tentative idea, tracked in the parked rurl issue the owner filed on 2026-12-02 (its id is not
in this repository's tracker). Until rurl takes it, the gaps stay as robotstxtr byte steps, and
none of them blocks this note.

## 7. The origin key once rurl's legacy reading goes

**Done (ROBO-bbnrfsky, section 9).** Every call below names `url_standard = "whatwg"`, the rurl
floor is 3.1.0, and the tripwire pins the WHATWG readings (section 2). The text below is the
analysis as it stood before.

At robotstxtr's former floor (rurl 3.0.1) and at v3.1.0, `.url_standard_choices` is
`c("rfc3986", "whatwg")`, and `url_standard = NULL` is the legacy reading, "frozen byte-for-byte
by ADR 0007" (rurl v3.0.1, `R/parse.R`). It has no name, so it cannot be pinned explicitly. On
rurl's main branch it is being removed, not just left unnamed. Its development NEWS says: "The
default `url_standard` is now `"whatwg"`, and `NULL` means `"whatwg"`" (`RURL-mbhuhwzk`).

On the next rurl release, every call that names no `url_standard` switches to WHATWG with no change
here: `robots_origin()`, `robots_host_fold()`, `redirect_url_parts()`, `sitemap_parse_batch()` and
`sitemap_value_diagnostic()`. `127.1` would then read as `127.0.0.1`, `\` would separate the path,
hosts would be UTS #46 mapped, and the tripwire test "the URL parse stays rurl's default reading"
would go red. The gate resolves dependencies afresh from CRAN, so this can turn the gate red on an
untouched tree.

**Status quo.** The ticket states the current policy: "The origin key follows RFC 3986 plus
IDNA". The choice below is the owner's (section 8, point 7); nothing here decides it.

**Recommended: the origin key reads WHATWG** (`url_standard = "whatwg"`). It agrees with ssrfr
and the redirect-hop log, so the origin key and the fetch read one URL. UTS #46 mapping is then
rurl's host parse, and `robots_host_fold()`'s punycoder step may become redundant, which closes
the host-fold gap. `https://evil.com\@good.com/x` then reads as `evil.com`; ssrfr refuses that
URL as a parse differential anyway, and so, since the owner's rule in section 9, does the origin key.

The alternatives:

- `url_standard = "rfc3986"` keeps "RFC 3986 plus IDNA" by name, but rurl's main branch rejects
  directly written non-ASCII under it (`RURL-pntbujzc`), so `bücher.example` fails, and Unicode
  domains matter.
- Capping rurl below its next release only delays the switch. Not recommended.

The follow-up under the recommendation, not part of this note, is ROBO-bbnrfsky: pin
`url_standard = "whatwg"` explicitly in each rurl call listed above; rewrite the tripwire test to
pin the WHATWG readings; re-check ROBO-ujuviczh (empty authority) under it; check whether the rurl
floor must move, since ADR 0002 §6 records that WHATWG encoding differs between rurl 3.0.1, 3.1.0
and its main branch; and update `robots_fetch()`'s "the URL itself is parsed as before", which
agrees with this note while the legacy reading stands.

## 8. Open points

Each with a recommendation:

1. **The `google` default.** Recommended: keep `remove_dot_segments` (today's `"rfc3986"`) and no
   vendor step, as target-encoding-matrix.md's proposal keeps every default until ROBO-oxfpgdrx
   reports. `escape_high_bytes` stays opt-in.
2. **Whether `escape_high_bytes` also escapes a raw space.** RFC 3986 requires it,
   `MaybeEscapePattern` does not do it to rules, and w3 shows the decision moving
   (target-encoding-matrix.md, "Proposal", decision 1). Recommended: bytes `>= 0x80` only, with a
   raw space left to a separate step if evidence asks for one.
3. **The disagreement flag (ADR 0002 §7) under a step list.** Recommended: computed only when the
   list equals the `"rfc3986"` or `"whatwg"` sugar; any other list gets `NA` with a note, as an
   agent reader does today.
4. **The unmeasured note (`agent_unmeasured_v1()`) under an override.** Recommended: it belongs to
   the reader's evidence, so it stays under the reader's default list and is dropped when the caller
   overrides the list.
5. **When the `yandex` default changes.** Recommended: with ROBO-polznjqh and ROBO-spssfbdo, not
   before, and with a NEWS line then. That NEWS line also says that yandex rows'
   `preprocessing_disagreement` becomes `NA` under the new default (point 3).
6. **`url_normalization` on an engine reader with a multi-step default.** Today an engine reader's
   default is the `"rfc3986"` sugar, so the two coincide; under the proposed `yandex` default they
   would not. Recommended: an omitted `url_normalization` means the reader's default list, and an
   explicit value replaces that list with the sugar's list, so `url_normalization = "rfc3986"`
   on `yandex` gives `remove_dot_segments` alone. The argument's documented `"rfc3986"` default
   then reads as "the reader's default", a change the v1 contract has to state.
7. **The origin key's `url_standard` once rurl's legacy reading goes** (section 7). Status quo
   then: "RFC 3986 plus IDNA", through rurl's unnamed legacy reading. Recommended: `"whatwg"`, with
   the follow-up section 7 lists. Alternatives: `"rfc3986"` (fails directly written Unicode hosts),
   or a rurl cap (delays only). Decided: `"whatwg"` (section 9).

## 9. Maintainer decisions

The owner, 2026-12-03, on ROBO-kcyfplaz: "accept, with changes". Built in
ROBO-kcyfplaz (schema revision `2026-12-03.1`;
[engine-contract-v1.md](../engine-contract-v1.md), "URL steps,
experimental").

- **Section 5 ships as experimental**, on both v1 facades, for every reader,
  together with the opt-in Google `escape_high_bytes`. The step layer is a
  developer and research tool for learning what crawlers actually do, not a
  public endpoint to market, and is documented as experimental.
- **Fixed catalog order**, whatever order the caller gives (section 3,
  "Order"). `collapse_slashes` is not built: no reader uses it.
- **Point 2:** `escape_high_bytes` escapes bytes `>= 0x80` only, never a raw
  space (the owner's 2026-11-27 ruling), and in the path and query only:
  never the scheme, the authority or the fragment.
- **Point 3, changed:** the disagreement flag is computed only for the
  `"rfc3986"` and `"whatwg"` recipes (`remove_dot_segments` or
  `whatwg_serialize` alone); any other recipe gets `NA` with a reason
  saying the flag is not available, so it never reads as agreement.
- **Point 4, changed:** under a recipe other than the reader's default, the
  evidence note is replaced by a custom-recipe notice, not dropped; a recipe
  equal to the reader's default keeps the original note.
- **Point 6:** deferred until a multi-step reader default lands.
- No behavior changes when no recipe is given.

Points 1 (the `google` default stays `remove_dot_segments`) and 5 stand as
recommended. Point 7 is decided at the end of this section.

Amendment (2026-12-03, ROBO-omdhzehf): `disagreement_clients` names client
families for raw bytes too, described in this note's vocabulary: when the
input's path and query, as given (no dot segment removed), with
`escape_high_bytes` applied equal the `"whatwg"` form, it names the
surveyed clients per component (path or query), as ADR 0002 section 7
records. It reads the input, not the `"rfc3986"` form, so a literal dot
segment stays neutral. The flag's scope is unchanged (point 3): a recipe
that contains `escape_high_bytes` is still `NA`, never named.

The owner, on ROBO-bbnrfsky: "accept". Built in ROBO-bbnrfsky.

- **Point 7:** every rurl URL parse names `url_standard = "whatwg"`: the
  origin key (`robots_origin()`, `robots_host_fold()`,
  `redirect_url_parts()`) and both Sitemap paths (`sitemap_parse_batch()`,
  `sitemap_value_diagnostic()`). `robots_host_fold()` and its punycoder step
  stay; dropping them is a later cleanup.
- Pins that moved: a Sitemap value `http://127.1/s.xml` is
  `sitemap_internal_host` (127.0.0.1), not `invalid_sitemap_url`, and
  `https://example.com/site map.xml` has no row, its space escaped as
  `%20`; `redirect_url_parts()` reads `https://evil.com\@good.com/x` as
  `evil.com` (`robots_origin()` refuses it, rule below), and
  `robots_origin()` keys `http://127.1/x` as `127.0.0.1`.
- Other verdicts that moved (the same on rurl 3.1.0 and main). Their test was
  retired on 2026-12-11; `test-robots-origin-vector.R` holds the origin key
  of a raw tab and of a second `@`. Since #222 it holds the `redirect_url_parts()`
  readings below too, and `test-sitemap-host.R` the numeric hosts:
  - A tab in the host or right after `//` is stripped by the Sitemap check
    and `redirect_url_parts()` (`http://exa<TAB>mple.com/x` reads as
    `example.com`); the origin key refuses it (rule below, arm b).
  - A numeric IPv4 host is the address it names (`0x7f.1`, `0177.0.0.1`,
    `2130706433`, `0x7f000001`, `127.0.1`, `10.1`, `0`, `169.254.43518`,
    `0xa9fea9fe`): a Sitemap value on one is `sitemap_internal_host`.
  - The last `@` ends the userinfo: `http://a@b@c.example/x` reads as host
    `c.example` in the Sitemap check and `redirect_url_parts()`; the origin
    key refuses it (rule below, arm c).
  - A numeric last label (`foo.0x10`), a forbidden host code point
    (`exa|mple.com`) and a host UTS #46 maps to one (`⒈.example`) are invalid.
  - An IPv4-mapped IPv6 host keys in hex pieces: `[::ffff:7f00:1]`.
  - `redirect_url_parts()` gives a host for `http:example.com/s.xml`,
    `http:/example.com/s.xml` and `http:\\localhost\x` (none is an empty
    authority, which ROBO-ujuviczh refuses), and drops dot segments:
    `/s.xml\..\x` is `/x`, and `robots_url_key()` of `…/a/../robots.txt`
    is the robots.txt key.
- This is robotstxtr's own reading of a URL: the origin key, the Sitemap
  checks, the redirect-hop log and ssrfr all parse with rurl's WHATWG
  reading. The Google matcher does not: it takes its path from the raw
  string, as Google's library does (`GetPathParamsQuery()`), so the two
  readings can split one URL. For `https://evil.com\@good.com/x` the WHATWG
  origin is `evil.com` and the matcher's path `/x`, while `evil.com` would
  be asked for `/@good.com/x`. The owner's rule (2026-12-04, "A-narrow"):
  `robots_origin()` gives NA, invalid input, when the raw string
  (a) holds a `\` before the query, (b) holds a tab, LF or CR anywhere
  (WHATWG strips them), (c) has an authority whose strict RFC 3986 host
  (the raw authority split by `url_split_rfc3986_v1()`, its non-ASCII
  octets percent-encoded as RFC 3986 section 2.5 writes them, and read by
  rurl's `"rfc3986"` reading, then read again the WHATWG way, so `127.1` or an
  upper-case IDN letter is the same host) is not the WHATWG host, or that
  RFC 3986 refuses, as for `a@b@c.example` (and so for an RFC-invalid
  userinfo such as `u x:p`), or (d) holds a `;` anywhere in the raw
  authority (owner, option A, 2026-12-04). Arm d is there because
  `GetPathParamsQuery()` starts the path at the first `/`, `?` or `;`
  (src/robots.cc): `https://user;@good.com/private` keyed `good.com` while
  the matcher read `/;@good.com/private` and allowed it against
  `Disallow: /private`, and `https://good.com;@evil.com/x` keyed `evil.com`;
  `https://exa;mple.com/x` and `https://a;b@example.com/x` are refused with
  them. A `;` in the path or query splits nothing and stays valid.
  Differences in percent-encoding and dot-segment removal only stay valid
  (`O'Brien` in a query, `/a/../b`, `"<>{}^` in a path). An empty raw
  authority (`https:///host/x`) is refused by the ROBO-ujuviczh rule below,
  before this one. Every caller keying an
  origin (`robots_fetch()`, `allowed_by_robots_url()`, the v1 facades,
  `destination_origin()`) reads the NA as invalid input, except that
  `robots_evaluate_url_v1()` under the `"whatwg"` reading, whose matcher
  reads the WHATWG serialization, keys that serialization instead, as
  nothing splits there. The Sitemap check
  and `redirect_url_parts()` are unchanged. The reading is not a model of
  any crawler's URL parser; how crawlers read malformed Sitemap URLs is
  ROBO-vszgcrkb's question. Answered on 2026-12-25: no crawler's reading is
  reported beside a refusal, and this layer gets no step for one
  (`design/sitemap-url-crawler-readings.md`, "Decision").
- The rurl floor is 3.1.0, the latest release. Tests pin only values that
  are the same on rurl 3.1.0 and on rurl's main branch.
- Before merging, the corpus Sitemap values are diffed under the legacy and
  the WHATWG readings, and the counts of changed verdicts reported.

The owner, on ROBO-ujuviczh: "accept". Built in ROBO-ujuviczh. This is the
re-check of the empty authority that section 7 asked of the WHATWG reading;
ROBO-bbnrfsky did not record it.

- **The re-check:** pinning `url_standard = "whatwg"` did not close the gap.
  WHATWG skips the extra slashes of a special URL, reads `\` as `/` and
  removes a tab, LF or CR anywhere, so rurl reads `https:///example.com/`,
  `https://\example.com/` and `https://<tab>/example.com/` as host
  `example.com`.
- **The rule:** an http or https URI with an empty host is invalid (RFC 9110
  section 4.2.1), applied on top of the WHATWG parse. One byte check,
  `empty_authority()`, refuses an authority that the scheme's two slashes
  (`/` or `\`) leave empty: followed at once by `/`, `\`, `?`, `#` or the end,
  after WHATWG's tab, newline and leading-blank removal. `robots_origin()` is
  `NA` for it, `redirect_url_parts()` is `NULL`, and `sitemap_value_precheck()`
  flags it as `invalid_sitemap_url`, which newly covers `https://\s.xml`.
  `robots_origin()` refuses it before the parse, so it never reaches
  `origin_host_split()`, whose arm c refuses it as well: an empty
  authority has no RFC 3986 host. `https:///@good.com/private` and
  `https:///x@good.com/private` are invalid input to every caller keying an
  origin, as above, and ROBO-lpsmbnmp's pin that `https:///BÜCHER.example/x`
  keys `bücher.example` no longer holds.
  Under the `"whatwg"` reading the v1 facade keys the WHATWG serialization
  (above), so it keeps WHATWG's slash folding: `https:///@good.com/private`
  keys `good.com` and matches `/private`, one URL, not a split.
- `https:\\example.com\x` keeps host `example.com` in `redirect_url_parts()`:
  its authority is not empty. `https:/host` and `https:host` are out of
  scope; `robots_origin()`'s scheme guard already refuses them.
- **Raw blanks in a Sitemap value:** the ROBO-bbnrfsky pin above, that
  `https://example.com/site map.xml` has no row, no longer holds.
  `sitemap_value_precheck()` refuses a value that, after the parser's trim,
  holds a space, tab, VT, FF, DEL or other control byte, the set a full-URL
  rule value may not hold, as `invalid_sitemap_url`. WHATWG would escape it
  as `%20` (or drop the tab) and pass the value. An escaped `%20` stays
  valid. So the ROBO-bbnrfsky note above, that the Sitemap check strips a
  tab in the host or right after `//`, no longer holds either: it is
  `invalid_sitemap_url`. Only `redirect_url_parts()` still strips it.

Amendment (2026-12-07, ROBO-tfvxuyke): section 4's `chatgpt` row says the
request was not seen. It now is: on 2026-12-07 ChatGPT-User's lower-case
`%7b` and `%2b` arrived at the edge as `%7B` and `%2B` (AGEN-bazlvbok, one
host, one day; agent-view-research
access-and-blocklists/robots-parser-ports.md, "Hex case of `%7B` and
`%2B`"). On OpenAI's side that happens after the model's call, and whether
it comes before or after the robots.txt check is unknown, so
`uppercase_escapes` before matching stays INFERRED from the one verdict of
2026-11-26. The case of `%7B` did not matter in the rule or the URL
(observed; inconclusive for OpenAI's API on the strict reading, which
drops refusals of unconfirmed wording), and `%2B` is inconclusive. No step
and no default changes.

Amendment (2026-12-16, ROBO-mqsxyqkl): the ROBO-ujuviczh rule covers an
origin, `redirect_url_parts()` and a Sitemap value, but not the target of a
robots.txt redirect. ssrfr parses a `Location` the WHATWG way and checks
that rurl and libcurl agree on the host; for `https:///b/robots.txt` both
read `https://b/robots.txt`, so the hop was requested, and the validator
then reported b's file as another site's.

- **The rule:** a 3xx whose `Location` has an empty authority followed by a
  path is not followed. `acquire_empty_authority()` reads the `Location`
  after WHATWG's tab, newline and leading-blank removal, with `\` as `/`:
  an `http` or `https` one, or a scheme-relative one (which inherits the
  chain's `http` or `https`), whose slashes number three or more and are
  followed by something other than `/`, `\`, `?` or `#`. So
  `https:///b/x`, `http:///b/x`, `///b/x` and `\\\b/x` stop the chain.
  It is not `empty_authority()`, whose contract for its three callers is
  unchanged: that one needs a scheme, and also matches a bare `https://`.
- **Where:** in `acquire_robots()`, after the over-budget check (a sixth
  redirect stays `over_budget`) and before the target hop is prepared, so
  nothing is requested and no name resolved. Not in `acquire_prepare_hop()`,
  which is the seam the tests replace. So it also runs before ssrfr's
  checks of the target, and what follows the slashes is never read as a
  host: `https:///169.254.169.254/x`, `https:///127.0.0.1/x`,
  `https:///[::1]/x`, `https:///%2F/x`, `https:///\xff/x` (a byte that is
  not UTF-8) and `https:///:80/x` report `empty_authority` with no
  `safety_block_reason`, where before they were ssrfr's `cloud-metadata`,
  `loopback` or `parse` refusal (an address class read `unreachable_local`
  under `crawler`). Kept so: it is what Googlebot was observed
  to do (stop at the 3xx, never resolving the host the path names), and
  either way nothing is fetched.
- **What it records:** `terminal_redirect_reason = "empty_authority"`,
  `fetch_outcome = "redirect_error"`, `evidence_status =
  "http_protocol_error"`, the 3xx as `final_http_status`, the raw
  `Location` as `location_header` and as the hop's `location_target` (its
  WHATWG resolution names a host never requested), and `redirect_count`
  not incremented. The policy category `redirect_empty_authority` reads
  google `allow_all`, provenance `observed`: Googlebot did not follow such
  a redirect and crawled the host as if it had no robots.txt
  (design/sitemap-url-crawler-readings.md, 2026-12-11). Bing did not follow
  one either, but whether it then crawls is pending, and Yandex had not
  read the file, so they, `rfc9309` and `assumed_rfc9309` are
  `documentation_gap`. The validator reports
  `acquisition_redirect_empty_authority` (error). Schema revision
  `2026-12-16.1`.
- **Out of scope:** a bare `https://`, `https:///`, `https:////` or `//`,
  or one whose slashes are followed by `?` or `#` (`https:///?q`), names no
  host. WHATWG fails to parse it, so ssrfr refuses it as `parse`
  (`safety_refused`), as before; no crawler was probed with it. Another
  scheme (`ftp:///x`) stays a `non_http_target`.

Amendment (2026-12-31, #246): sections 3 and 4 list no step that decodes an
escape. Claude-User and ChatGPT-User were seen to do so on two test hosts
([reserved-escapes.md](../reserved-escapes.md#what-claude-user-and-chatgpt-user-do)),
so the catalog gains four steps, all on the path only and in this order after
`uppercase_escapes`: `decode_path_escapes`, `decode_path_semicolon`,
`decode_path_unreserved` and `encode_path_plus`. The first and third join the
default of `claude`, all four that of `chatgpt`. rurl has no equal: its decoding
takes every unreserved escape, `%2E` included, and no reserved one.

- **Order.** An escape is read once. `decode_path_unreserved` can write a digit
  that completes a new escape (`%%33B`), so it runs after the other two.
- **Two checks are not a step.** Claude-User refuses a URL if either the decoded
  one or the one as written is blocked. A step list makes one URL, so the second
  check belongs to the reader (`agent_checks_written_v1()`), and a call whose
  `url_steps` differ from the reader's own list does without it. The row names the form that decided. The
  alternatives were a column for the second URL, which only one reader would
  fill, and matching a rule in both spellings, which would give a row whose
  `matcher_url` doesn't match its own rule.
- **Schema revision** `2027-01-01.2`.

Amendment (2027-01-01, #251): the catalog gains `rebuild_query_claude` and
`rebuild_query_chatgpt`, in this order at its end, each the last default step of
its reader. They write a query anew from its parameters, as the two agents were
seen to (same page).

- **Two steps, not one with settings.** The agents differ in where they split,
  what they drop, how they sort and which characters they escape, so they share
  only the idea.
- **A query with a part that was not measured is left whole,** and the note says
  that the answer is approximate, under a reader and in a list of the caller's.
  So `encode_query_slash` stays in the default of `claude`: it was measured for
  such a query too.
- **Both in one list** run one after the other: ChatGPT-User's rules then read
  what Claude-User's wrote.
- **Schema revision** `2027-01-01.2`.

Amendment (2027-01-02, #273): the catalog gains `decode_path_dot`, before
`decode_path_unreserved`, and `decode_query_unreserved`, after it, and `gemini`
its first default steps: `uppercase_escapes` and these three
([reserved-escapes.md](../reserved-escapes.md#what-gemini-does)).

- **Steps of their own.** `decode_path_unreserved` leaves a query alone, which
  the other two agents write anew by rules of their own, and a dot, which they
  were not asked about. To widen it would change their lists.
- **A dot segment stays an escape** (`/%2e%2e/`): Gemini was not asked about it,
  so the reader takes no folder step and its note names it. The dot runs before the letters and
  digits, as one of those can complete an escape (`%2%65`).
- **Schema revision** `2027-01-01.3`.
