# robotstxtbing compatibility contract v2

> **robotstxtr copy, pinned to robotstxt-cpp-bing commit `a873cbc`**
> (`a873cbc5d80fd3f39c1cc162e5d6889c279760de`, the target of tag `0.6.0`).
> Apart from this note, the file is byte-identical to
> `design/robotstxtbing-v2-spec.md` at that commit (ROBO-wlhiavfz; resynced by
> ROBO-jtsmzesl, ROBO-tteivedo, #86, #129 and #203). The draft revision and evidence
> cutoff below are upstream's; for the vendored payload,
> `inst/vendor/robotstxtbing/MANIFEST.dcf`
> (`SiblingSpecRevision: 2027-01-01.1`, `SiblingEvidenceCutoff: 2026-11-26`)
> is the release authority.
>
> robotstxtr vendors `robotstxtbing` 0.6.0 (tag object `6d3c40f1`, commit
> `a873cbc`, the manifest's `PayloadCommit`), so the payload is the release
> this revision describes. The robotstxtr integration contract for it is
> `design/robotstxtbing-integration-v7-spec.md`.

- Status: **architecture approved; compatibility semantics remain
  evidence-gated**
- Contract ID: `robotstxtbing.compatibility/v2`
- Draft revision: `2027-01-01.1`
- Evidence cutoff: 2026-11-26
- Supersedes: `robotstxtbing-v1-spec.md` from the pre-migration project history
- Product-boundary decision: FP `BING-rvnkadzd`
- Specification review and owner approval: FP `BING-jeeycsyh`
- Standalone migration source: robotstxtr commit `e1a8b4edca67b769490e199275401c37b188a69c`
- Migrated source SHA-256: `7878546ad241733240865b62130121957e865855ad1750acbacdbdfd09dc9130`
- Releases (note dated 2027-01-01): `robotstxtbing` 0.1.0 shipped spec
  revision `2026-07-23.1`; 0.2.0 shipped `2026-12-05.1`; 0.3.0 shipped
  `2026-12-13.1`; 0.4.0 shipped `2026-12-24.1`; 0.5.0 shipped `2026-12-26.1`;
  0.6.0 ships `2027-01-01.1`

This document replaces the v1 draft as the approved architecture contract.
V1 correctly protected the evidence boundary, but left engineering
choices and empirical Bing questions in one open-clause register. V2 resolves
the engineering architecture. The remaining gates in section 17 are exact
evidence slots: observations may fill them, narrow the claimed profile, or
remove a feature, but may not silently redesign the API or parser.

The key words **MUST**, **MUST NOT**, **SHOULD**, **SHOULD NOT**, and **MAY**
describe the project contract. They are Bing claims only where an expectation
or source identified in a frozen release manifest gives them a Bing evidence
grade.

## 1. Critical review of v1

V2 resolves these material defects in the v1 draft:

| V1 defect | V2 disposition |
| --- | --- |
| Architecture, project fallbacks, and unknown Bing semantics were all “open clauses.” | Sections 3–16 freeze architecture and project behavior. Section 17 contains evidence gates only. |
| A public profile name was conflated with robots group tokens and historical aliases. | Section 8 separates evaluator profile identity, accepted API spelling, tester label, and ordered group-selection tiers. |
| `ParseResult` could not report a safety-limit rejection and promised a policy for every input. | Parsing is all-or-nothing with an explicit `ParseStatus`; no partial policy is exposed. |
| Three independent optionals in `EvaluationResult` admitted contradictory states, and decision source was coupled to original rule type. | An evaluation status guards one optional `Decision`; source `rule` is separate from the preserved Allow/Disallow rule type. |
| Resource ceilings and exhaustion behavior were release blockers but had no values or truthful outcomes. | Section 7 freezes byte, record, rule, target, and matching-work ceilings as project behavior. |
| Parser recovery was a list of questions rather than a grammar and state machine. | Section 9 defines the scanner, lexer, record classification, grouping state, and malformed-record behavior. |
| Metadata was called immutable but its scope, validity, duplicate behavior, and relation to groups were undefined. | Section 11 defines global Sitemap entries and group-associated Crawl-delay observations without scheduler semantics. |
| Winning-rule reporting was made conditional on what the tester UI displays. | Section 10 separates access-decision evidence from deterministic project reporting among equivalent duplicate winners. |
| The evidence corpus layout existed, but the relationship between live evidence, compiled semantics, and a release was unspecified. | Section 5 makes the frozen release manifest the sole bridge; runtime behavior never reads mutable evidence files. |
| The robotstxtr adapter requirement named “v2” without defining status and revision mappings. | Section 16 freezes the required adapter boundary and lossless outcome mapping. |
| Several normative `MAY` clauses left implementers to choose behavior. | V2 either chooses one behavior or marks the matter as a release evidence slot with only narrow/drop dispositions. |

The v1 evidence policy, clean-room boundary, and refusal to claim fetch or
production-crawler equivalence remain sound and are retained.

## 2. Product and claim boundary

`robotstxtbing` is an independent, unofficial, clean-room C++17 library that:

- parses a caller-supplied in-memory `robots.txt` byte sequence;
- evaluates an origin-form HTTP request target under an identified built-in
  Bing crawler profile;
- reports an owning decision and matched source rule;
- exposes immutable Sitemap and Crawl-delay observations; and
- performs no I/O and owns no fetch, cache, or scheduling policy.

> **Amendment 2026-11-29 (maintainer decision A, 2026-11-28; BING-qbleilcu).**
> The second bullet still holds for
> `Policy::Evaluate`. `Policy::EvaluateToken` (section 6.2) also evaluates a
> target for any other RFC 9309 product token, in the generic token mode of
> section 8, graded `project_behavior`. That mode is no built-in Bing crawler
> profile and claims no Bing behavior.

The library has three contract layers:

1. **Engineering contract** — API, ownership, limits, deterministic parser
   mechanics, errors, packaging, and concurrency. These are project choices.
2. **Semantic profile revision** — exact record acceptance, group selection,
   pattern language, and winner behavior for `Bingbot` and `AdIdxBot`. Every
   compatibility-affecting cell is backed by accepted evidence.
3. **Release manifest** — immutable IDs and hashes selecting the exact source
   records, expectations, project-behavior vectors, contract revision, and
   semantic profile revisions shipped in one library release.

The project may claim only bounded tester/document compatibility. It MUST NOT
claim complete production-crawler equivalence. The July 2020 Microsoft
statement that the then-current tester used the production parser is dated
corroboration, not proof of current transport, fetch, caching, scheduling, or
unexposed crawler behavior.

### 2.1 Non-goals

The core does not own or perform:

- retrieval of `/robots.txt` or absolute-URL parsing;
- HTTP status, redirect, DNS, network, TLS, cache, or last-known-good policy;
- SSRF or HTTPS-downgrade enforcement;
- HTTP User-Agent parsing, bot authentication, or crawler detection;
- Crawl-delay selection, combination, sleeping, rate limiting, or scheduling;
- sitemap fetching, validation, resolution, or deduplication;
- Unicode normalization, percent decoding, dot-segment removal, or URL
  canonicalization;
- generic RFC 9309 validation or a selectable Google/RFC/Yandex mode (the
  generic token mode of `Policy::EvaluateToken` is neither; see §8's amendment of
  2026-11-29, BING-qbleilcu); or
- runtime plugins, runtime profile files, or mutable evidence loading.

## 3. Repository, build, and dependency contract

The names and baseline are frozen:

```text
repository:          robotstxtbing
CMake package:       robotstxtbing
installed target:    robotstxtbing::robotstxtbing
C++ namespace:       robotstxtbing
language baseline:   C++17
license:             Apache-2.0
runtime dependency:  C++17 standard library only
```

The library is compiled, not header-only. The build MUST support static and
shared variants through the ordinary CMake `BUILD_SHARED_LIBS` choice, use an
export macro for shared-library symbols, and install self-contained public
headers plus relocatable CMake package configuration. A downstream consumer
gate MUST configure against the installed package and target.

Exceptions and the standard allocator are part of the 0.1 source contract.
The library does not require RTTI. Allocation and standard container size
failures propagate as standard exceptions; syntax errors and configured
resource-limit outcomes do not throw.

The 0.x line promises source and semantic compatibility only within the exact
contract and profile revisions advertised by the release. No public ABI
stability is promised before 1.0. Public symbols use `robotstxtbing` directly;
there is no inline ABI namespace in 0.x.

`robotstxt-cpp` is a pinned comparative baseline only. It MUST NOT be linked,
wrapped, copied, or used to generate Bing expected outcomes. Patterns and
processes from `robotstxtyandex` may inform repository tooling, but its code and
accepted semantics are not Bing evidence or implementation input.

`robotstxtr` may consume only a pinned released archive or vendored release
snapshot with recorded provenance. It MUST NOT fetch the sibling repository at
R package build or runtime.

## 4. Evidence contract

### 4.1 Grades and lifecycle

Every behavioral expectation has exactly one grade:

| Grade | Meaning |
| --- | --- |
| `documented` | A dated Bing or Microsoft primary source directly supports the exact expectation. |
| `tester_observed` | Accepted, dated Bing Webmaster Tools tester observations support the exact expectation. |
| `project_behavior` | The project deliberately chooses deterministic behavior where Bing evidence is unavailable or inapplicable. |

RFC 9309 predictions and pinned-Google results are separately labelled
comparisons and never behavioral grades.

Raw observations progress through:

```text
planned -> staged -> submitted -> terminal -> independently_reviewed
```

Reviewed expectations progress through:

```text
candidate -> accepted -> superseded
```

Raw observations are append-only. A contradiction adds an observation and
supersedes an expectation; it never rewrites history.

### 4.2 Promotion threshold

A documented matcher expectation MUST cite a dated primary source and bind an
exact body hash, public profile, and request-target fixture. A tester-observed
expectation normally requires an exact retained fixture, terminal result,
independent transcription review, two concordant observations preferably on
different dates, and no unresolved transport ambiguity. An owner-approved
exception records its weaker basis and rationale.

Editable tester results cannot establish fetch, status, redirect, cache, or
scheduler behavior. Production claims in those areas require a current,
behavior-specific Microsoft source and remain outside this library regardless.

### 4.3 Current documentation boundary

The source inventory accessed on 2026-07-17 supports a bounded starting set:

- the current tester offers `Bingbot` and UI label `AdIdxbot`, evaluates a URL
  against editor content, and can identify a blocking statement;
- current authoring help says a Bingbot-specific section replaces the generic
  section, recommends ASCII or UTF-8, and documents canonical User-agent,
  Allow, Disallow, wildcard, Sitemap, and Crawl-delay authoring;
- current crawler help lists crawler identity `AdIdxBot` for Bing Ads; and
- current Bingbot help documents Crawl-delay windows from 1 through 20 seconds.

The 2008 joint REP post and 2012 Bingbot post are historical evidence for
probe hypotheses including longest rule, `*`, terminal `$`, and the
`bingbot`/`msnbot`/`*` priority. They do not silently become current semantic
profile cells. The 2020 tester post's `BingAdsBot` and the current UI's
`AdIdxbot` are recorded identities, not automatic robots-token aliases.

## 5. Revision and release-manifest model

`version.h` MUST expose non-owning views into static storage for:

```cpp
struct ContractInfo {
  std::string_view library_version;
  std::string_view contract_id;
  std::string_view contract_revision;
  std::string_view parser_revision;
  std::string_view bingbot_profile_revision;
  std::string_view adidxbot_profile_revision;
  std::string_view release_manifest_sha256;
};

const ContractInfo& contract_info() noexcept;
```

The release manifest is committed, immutable for a tag, and mechanically
validated. It contains:

- every `ContractInfo` field above except `release_manifest_sha256`, plus the
  evidence cutoff;
- every accepted expectation ID, grade, source/observation references, and
  content hash;
- every project-behavior vector ID and hash;
- schema versions and corpus inventory hash;
- compiler/package provenance and license inventory references; and
- explicit compatibility nonclaims.

`release_manifest_sha256` is computed over the finalized canonical manifest
bytes, which do not contain that hash. The digest is then compiled into
`ContractInfo`; there is no self-referential manifest field.

Runtime code MUST NOT parse corpus or manifest files. The selected semantics
are compiled into the library and tested against the manifest. Changing any
compatibility-affecting behavior requires a new profile revision; changing a
public result shape, limit outcome, or grammar contract requires a new contract
revision. A new corpus observation alone changes neither.

## 6. Public C++ API

### 6.1 Headers

```cpp
#include <robotstxtbing/diagnostic.h>
#include <robotstxtbing/inventory.h>  // added 2026-12-04 (BING-wkcgovqr), section 6.2
#include <robotstxtbing/limits.h>
#include <robotstxtbing/metadata.h>
#include <robotstxtbing/policy.h>
#include <robotstxtbing/result.h>
#include <robotstxtbing/version.h>
```

Every public header MUST compile by itself. Public enums have an explicitly
documented closed value set for a contract revision.

### 6.2 Policy and parse result

```cpp
namespace robotstxtbing {

enum class ParseStatus {
  parsed,
  body_limit_exceeded,
  line_length_limit_exceeded,
  record_limit_exceeded,
  rule_limit_exceeded,
};

struct ParseResult;

class Policy {
 public:
  Policy(const Policy&) noexcept;
  Policy(Policy&&) noexcept;
  Policy& operator=(const Policy&) noexcept;
  Policy& operator=(Policy&&) noexcept;
  ~Policy();

  static ParseResult Parse(std::string_view body);

  EvaluationResult Evaluate(std::string_view product_token,
                            std::string_view request_target) const;

  // Added 2026-11-29 (BING-qbleilcu); see sections 6.3, 8 and 13.
  TokenEvaluationResult EvaluateToken(std::string_view product_token,
                                      std::string_view request_target) const;

  // Added 2026-12-30 (robotstxtr#149); see that day's amendment below.
  TokenEvaluator PrepareToken(std::string_view product_token) const;

  const std::vector<SitemapEntry>& sitemaps() const noexcept;
  const std::vector<CrawlDelayEntry>& crawl_delays() const noexcept;

  // Added 2026-12-04 (BING-wkcgovqr); see the amendment below.
  const ParseInventory& inventory() const noexcept;
  // Added 2026-12-12 (BING-rmlmuqxr); see that day's amendment below.
  const ParseInventory& inventory(SelectionProfile profile) const noexcept;
};

struct ParseResult {
  ParseStatus status;
  std::optional<Policy> policy;
  std::vector<Diagnostic> diagnostics;
};

}  // namespace robotstxtbing
```

There is no public default constructor for `Policy`. `parsed` has a policy;
every other parse status has no policy and exactly one limit diagnostic,
emitted last. Diagnostics from completely classified earlier lines remain,
except `body_limit_exceeded` is checked before scanning and therefore has no
preceding diagnostics. Syntax and encoding irregularities do not fail parsing;
they produce a usable policy with stable diagnostics and deterministic
recovery. The parser never exposes a truncated or partially usable policy.

`Policy` owns or shares immutable storage and retains no caller view. Copy and
move operations are `noexcept`. A moved-from object may be destroyed or
assigned; other operations on it are outside the contract. References returned
by metadata accessors remain valid until that policy object is destroyed or
assigned.

> **Amendment 2026-11-29 (BING-vqhmiddi).**
> Moves are value-preserving: a moved-from `Policy` keeps the value it had, and
> every operation on it (`Evaluate`, `EvaluateToken`, `sitemaps`,
> `crawl_delays`) behaves as on a copy. Moving from a policy does not
> invalidate the references its metadata accessors returned. The move
> operations stay `noexcept`; a move costs a shared reference-count increment,
> and the source keeps that storage alive until it is destroyed or assigned.

> **Amendment 2026-12-12 (BING-rmlmuqxr): an inventory per profile.**
> Since section 9.2.4, the `bingbot` and `adidxbot` profiles can read a body
> differently from each other and from the generic token mode.
> `inventory(SelectionProfile)` returns the reading that profile's evaluations
> use. `inventory()` keeps reading the correctly spelled field names only, and
> equals `inventory(SelectionProfile::generic_token)`. The join promised below
> (line, type and value join an evaluation to its row) holds for the inventory
> of the profile that decided, `TokenSelection::profile`; `inventory()` has no
> rule row for a misspelled or colon-less access record. For a body with no
> additional form a profile obeys (§9.2.4), both calls return the same object.
> Since the amendments of 2026-12-30 (§9.2.4 and §9.3) the `bingbot` reading also
> differs for an `AllowAITraining` line and for a bare `User-agent:` line that
> ends a `*` group: the rules below such a line are orphans in it. Both calls may
> return different objects with equal content when a bare `User-agent:` line ends
> nothing. Since the amendment of 2027-01-01 (§9.2.4) a line such as
> `Disallow /a:/b` is a rule with the value `/b` in both profile readings.

> **Amendment 2026-12-04 (BING-wkcgovqr): the parse inventory.**
> `Policy::inventory()` returns this library's own parse of the body, read off
> the access-grouping IR the policy already retains (section 9.3), so it
> groups exactly as selection does and adds no parse. `robotstxtbing/inventory.h`
> defines it:
>
> ```cpp
> enum class InventoryRuleStatus { matchable, empty, inert_member, missing_leading_slash };
> enum class OtherLineKind { user_agent, sitemap, crawl_delay, unknown };  // unknown: any other line
>
> struct InventoryAgent { std::string value_raw; std::size_t line; };
> struct InventoryGroup {
>   std::size_t id;                      // 0-based position in groups
>   std::vector<InventoryAgent> agents;  // physical order, duplicates kept
>   std::vector<std::string> key;        // folded agent values, bytewise sorted, unique
>   std::size_t start_line;              // = SelectedGroup::start_line
> };
> struct InventoryRule {
>   std::optional<std::size_t> group_id;  // absent iff orphan
>   RuleType type;
>   std::string value_raw;
>   std::size_t value_offset;  // 0-based byte offset in the body
>   std::size_t value_length;
>   std::size_t line;
>   InventoryRuleStatus status;
>   bool orphan;
> };
> struct InventoryOtherLine {
>   OtherLineKind kind;
>   std::string name_raw;
>   std::string value_raw;
>   std::size_t line;
> };
> struct ParseInventory {
>   std::vector<InventoryGroup> groups;
>   std::vector<InventoryRule> rules;
>   std::vector<InventoryOtherLine> other_lines;
> };
> ```
>
> Each list is in physical order. Lines and offsets follow section 9.1 with
> its 2026-12-03 amendment. Every value is copied raw bytes: OWS-trimmed and
> cut before the first `#`, never decoded. A group's `key` holds each agent
> value with ASCII A-Z folded and every other byte kept (`*` stays `*`), in
> bytewise order, the comparison section 8 selection makes: a token names the
> group in the named tier iff its folded spelling equals one key, and a `*`
> key makes the group a wildcard-tier fallback, which applies only when no
> group is named and only to a profile with that fallback (adidxbot has none).
> Every `Allow` and `Disallow` line is a rule: orphan, empty and inert ones are
> listed, never dropped. The status is the first that applies of `empty`,
> `inert_member` (section 10's measured inert set), `missing_leading_slash`,
> `matchable`; a rule is a match candidate iff its status is `matchable` or
> `missing_leading_slash` and it is not an orphan. The evaluator compiles a
> candidate's `value_raw` as a section 10 pattern (`*` wildcard, final `$`
> anchor); `missing_leading_slash` implies no leading `/`. `RuleMatch::value`
> equals the matched rule's `value_raw`, so line, type and value join an
> evaluation to its row. `other_lines` holds every other non-blank,
> non-comment line: Sitemap, Crawl-delay and an empty-valued `User-agent`
> (which starts no group) by kind, and as `unknown` every unknown field name
> and every line the lexer does not read as a directive (no colon, an empty
> name, a non-ASCII name such as a BOM-prefixed `User-agent`). Its `name_raw`
> and `value_raw` are the lexer's split, both OWS-trimmed; a colon-less line
> has its whole trimmed line as `name_raw` and an empty `value_raw`. So every
> line that ends a stacked `User-agent` run (section 9.3) is in some list;
> only blank and comment-only lines are in none. Section 12's diagnostics
> still report the irregular lines. The inventory does not copy
> `ParseResult::diagnostics`, `sitemaps()` or `crawl_delays()`. Its reference
> stays valid as the metadata accessors' do, and concurrent reads are
> data-race free. A body with any limit status has no policy and so no
> inventory. The inventory is `project_behavior` and changes no evaluation
> result. It is a new public result shape, so under section 5 the next release
> carries a new contract revision; this amendment makes no bump.

> **Amendment 2026-12-05 (`BING-yhfmjkuj`, B2): named-tier membership and hex
> case.** Two sentences of the amendment above are narrowed. First, "a token
> names the group in the named tier iff its folded spelling equals one key"
> now holds for `adidxbot` and the generic token mode only. Under section 8's
> amendment of 2026-12-05 the Bingbot profile also names a group whose key is
> `bingbot` followed by `/`, SP or `*` and any bytes after it. The key is
> unchanged: a `bingbot/2.0` group keeps the key `bingbot/2.0`. Whether a
> profile selects a group is that profile's selection, not a property of the
> group, so a caller takes membership per token from `EvaluateToken`
> (`TokenSelection::groups`), as the 2026-12-04 entry in `docs/DECISIONS.md`
> foresaw. Second, "never decoded" stays true, but the evaluator does rewrite
> one thing when it compiles a pattern: the two hex digits of each `%HH` are
> upper-cased (section 10). `value_raw` keeps the raw bytes either way. The
> inventory's shape does not change.

> **Amendment 2026-12-26 (`robotstxtr#127`): named-tier membership.** "A token
> names the group in the named tier iff its folded spelling equals one key" now
> holds for the generic token mode only. Under section 8's amendment of
> 2026-12-26 the AdIdxBot profile also names a group whose key is `adidxbot`
> followed by a dot or an ASCII digit and any bytes after it, and the Bingbot
> profile a group whose key is `bingbot` followed by one. The key does not
> change: a `bingbot2` group keeps the key `bingbot2`. And section 10's
> amendment of the same day gives the status `inert_member` to values holding
> U+0110, U+2019 or U+20AC.

> **Amendment 2026-12-30 (`robotstxtr#149`), released in 0.6.0: one token, many targets.**
> `Policy::PrepareToken` picks the token's groups and compiles their rules once
> and returns them as a value:
>
> ```cpp
> class TokenEvaluator {
>  public:
>   // copy, move, assignment and destruction as for Policy, moves
>   // value-preserving
>   EvaluationResult Evaluate(std::string_view request_target) const;
>   const TokenSelection* selection() const noexcept;
> };
> ```
>
> For every token and target, `Evaluate(target)` MUST equal the status and the
> decision of `EvaluateToken(token, target)`, with section 13's precedence and a
> work budget of its own per call (section 7). `selection()` MUST equal the
> selection `EvaluateToken` reports for an evaluated target; it does not depend on
> the target. It is null iff the token is outside RFC 9309's grammar, and every
> `Evaluate` then returns `unsupported_profile`. The evaluator retains no caller
> view, shares the policy's storage and may outlive the policy. `Evaluate` changes
> no state, so concurrent calls are data-race free and a caller may stop between
> any two. An evaluator needs memory of `O(sum of its pattern bytes + rule count +
> selected User-agent lines)`. The addition is `project_behavior` and changes no
> result of the older functions. It is a new public function, so under section 5
> the next release carries a new contract revision; this amendment makes no bump.

### 6.3 Evaluation result

```cpp
enum class EvaluationStatus {
  evaluated,
  invalid_request_target,
  unsupported_profile,
  request_target_limit_exceeded,
  work_limit_exceeded,
};

enum class AccessDecision { allow, disallow };
enum class DecisionSource { rule, default_allow };
enum class RuleType { allow, disallow };

struct RuleMatch {
  RuleType type;
  std::string value;
  std::size_t line;
};

struct Decision {
  AccessDecision access;
  DecisionSource source;
  std::optional<RuleMatch> matched_rule;
};

struct EvaluationResult {
  EvaluationStatus status;
  std::optional<Decision> decision;
};
```

The only valid shapes are:

| Status | Decision payload |
| --- | --- |
| `evaluated` | present and one of the two rows below |
| any other status | absent |

| Source | Access | Matched rule |
| --- | --- | --- |
| `rule` | `allow` or `disallow` as defined by the profile | present with original type and value |
| `default_allow` | `allow` | absent |

An effective empty rule, if an accepted profile assigns one access meaning,
is reported with its original rule type, empty value, and source line. The
`rule` source deliberately does not derive access from the field name:
this can represent an empty Disallow that has an effective allow outcome
without fabricating an Allow record. No rejected, unsupported, or
resource-limited evaluation becomes default allow.

`Evaluate` copies any returned rule value and retains neither input view.
Apart from standard allocation/size exceptions while creating owning output,
it reports failures through `EvaluationStatus`.

#### 6.3.1 Token evaluation result

**Added 2026-11-29 (maintainer decision A, 2026-11-28; BING-qbleilcu).**
**Renamed 2026-11-29 (BING-ysvasgla; docs/DECISIONS.md): `SelectionBasis` and the field `basis` became `SelectionProfile` and `profile`, the tier `exact` became `named`, and `SelectedGroup`'s `line` and `declaration_lines` became `start_line` and `qualifying_user_agent_lines`. The BING-qbleilcu entry uses the old names.**
`Policy::EvaluateToken` returns:

```cpp
enum class SelectionProfile { bingbot_profile, adidxbot_profile, generic_token };
enum class SelectionTier { named, wildcard, none };

struct SelectedGroup {
  // First User-agent line, 1-based.
  std::size_t start_line;
  // Qualifying User-agent lines, 1-based, in physical order.
  std::vector<std::size_t> qualifying_user_agent_lines;
};

struct TokenSelection {
  SelectionProfile profile;
  SelectionTier tier;
  std::vector<SelectedGroup> groups;
};

struct TokenEvaluationResult {
  EvaluationStatus status;
  std::optional<Decision> decision;
  std::optional<TokenSelection> selection;
};
```

`EvaluationResult`, `EvaluationStatus` and `Decision` gain no field and no
enumerator. The only valid shapes are:

| Status | Decision payload | Selection |
| --- | --- | --- |
| `evaluated` | present, as in the tables above | present |
| any other status | absent | absent |

| Tier | Meaning | Groups |
| --- | --- | --- |
| `named` | at least one group names the token, even with zero rules | every such group |
| `wildcard` | no group names it; the profile falls back to `*` and a `*` group exists | every `*` group |
| `none` | no group applies; the decision is the default allow | none |

`groups` lists the groups in physical order, merged groups and zero-rule groups
included. `start_line` is the 1-based line of the group's first `User-agent`
line, and `qualifying_user_agent_lines` the 1-based lines of every `User-agent`
line that qualified the group at the deciding tier (those naming the token,
for `bingbot_profile` a B2-suffixed `bingbot/…`, `bingbot …` or `bingbot*`
line included (§8 amendment of 2026-12-05), and for both recorded profiles a
line whose value has a dot or a digit after the name (§8 amendment of
2026-12-26), or the `*` ones), in physical order.
For a recorded token, `status` and `decision` MUST equal what `Evaluate` returns
for the same inputs. `EvaluateToken` copies its output and retains neither input
view, as `Evaluate` does.

The library reports no provenance label. Its callers map the profile as follows:
`bingbot_profile` is `tester_observed` and `exact_else_wildcard` plus the B2
suffix boundary (§8 amendment of 2026-12-05): its three observed spellings
`bingbot/2.0`, `bingbot 2.0` and `bingbot*` are `tester_observed`, and the
generalization (any bytes after the boundary byte, a bare `bingbot/`, ASCII
case folding of the suffixed form) is `inferred`. `adidxbot_profile` is
`tester_observed` and `exact_only`, and `generic_token` is `project_behavior`
and `exact_else_wildcard`. Since the §8 amendment of 2026-12-26 both recorded
profiles also name a group by the name followed by a dot or an ASCII digit:
`bingbot2`, `bingbot.x`, `adidxbot2` and `adidxbot.x` are `tester_observed`, and
that amendment lists what is `inferred`. The mode names do not change: whether a
profile falls back to `*` is still all they say.

## 7. Fixed safety and complexity limits

These 0.1 values are explicit `project_behavior`, not Bing limits:

```text
maximum body bytes:              2,097,152
maximum physical line bytes:        65,536
maximum classified records:         65,536
maximum retained access rules:      16,384
maximum request-target bytes:        65,536
maximum matcher work units:      67,108,864
```

`limits.h` exposes these as `inline constexpr std::size_t` values. A physical
line limit counts payload bytes excluding its terminator (CR, LF or CR LF);
the 0.1.0 wording, "excluding LF or CRLF", was amended on 2026-12-03 by §9.1
(`BING-yhfmjkuj`). Classified records are recognized, unknown, and malformed
nonblank/noncomment lines. Access-rule count includes retained empty,
malformed-known, and orphan access records even though an orphan can never
become a matching candidate.

Limits are checked before committing the item that exceeds them. Parse checks
the body limit before scanning, the physical-line limit while scanning, and
then record before rule count for each source line. The first exceeded limit is
the terminal parse status. A parse-limit outcome returns no policy; evaluation
limits return no decision. There is no prefix truncation, fail-open conversion,
or partial winner. For the parse and size limits (body, physical line,
classified records, retained access rules, and request-target bytes), boundary
vectors at limit minus one, limit, and limit plus one are release-gating. The
matcher work limit is gated by the adversarial complexity suite of section 10
instead, because which input exhausts it depends on the matching algorithm.

Matcher work is a budget of `kMaxMatcherWorkUnits` units per evaluation,
charged while matching (adopted 2026-11-23, `BING-bziohhmb`; this replaces an
earlier precomputed additive budget). The matcher charges one unit per byte
comparison it performs. All candidate rules of one `Evaluate` call draw on one
budget, in source order, and the budget is a monotone latch: once a charge
would overrun the remaining units it stays exhausted. Work that reaches exactly
the maximum is permitted. The comparison that would exceed it ends the
evaluation with `work_limit_exceeded`, in whichever rule it falls; no winner is
reported from the rules already matched. The outcome is deterministic for a
given revision, body, product token, and target. It is not invariant under
matcher changes: a change to the matching algorithm that alters the number of
comparisons can alter which inputs exceed the budget. The earlier precheck, in
which each candidate rule cost its pattern bytes plus the request-target bytes
plus one, summed before any rule was evaluated, is withdrawn, and with it the
claim that the public outcome is invariant under safe matcher optimizations.

The budget counts byte comparisons only. Pattern compilation, the length
checks made before a comparison, rules made only of `*` and a terminal `$`, and
the comparison for the second value of an index `Allow` (section 10, amendment
of 2026-12-31) are not charged. That uncharged work is bounded by the parse limits instead, at
`O(sum of candidate pattern bytes + candidate rule count)` per evaluation. A
`TokenEvaluator` compiles once, when it is made, under the same bound.

Candidate membership is determined by the selected frozen semantic-profile
revision: group selection, record eligibility, and active pattern primitives
are applied before matching begins. Consequently the same body and target may
have a different work outcome under different profile revisions, but the
result is deterministic within the revision published by `contract_info()`.

These limits bound the core only. A fetcher may impose a smaller acquisition
limit, but the adapter must report that as acquisition policy rather than a
Bing matcher result.

## 8. Profiles, labels, and group-selection tiers

Four concepts MUST remain distinct:

| Concept | Example | Meaning |
| --- | --- | --- |
| Public profile | `Bingbot` | Finite evaluator behavior selected by the caller. |
| Accepted API spelling | `bingbot`, `BINGBOT` | Locale-independent ASCII-case variants resolving to the same public profile. |
| Tester UI label | `Bingbot`, `AdIdxbot` | Recorded UI selection used to collect evidence. It is not parsed as a robots field. |
| Group token/tier | `bingbot`, possibly `msnbot`, `*` | `User-agent` field value considered within one profile's selection algorithm. |

Version 0.1 supports exactly public profiles `Bingbot` and `AdIdxBot`.
`product_token` is resolved by locale-independent ASCII case folding against
exact complete tokens `bingbot` and `adidxbot`. Empty, affixed, historical, or
other strings return `unsupported_profile`. In particular, `msnbot` and
`BingAdsBot` are not public API aliases.

> **Amendment 2026-11-29 (maintainer decision A, 2026-11-28; BING-qbleilcu).**
> The paragraph above still holds for
> `Policy::Evaluate`, which MUST keep returning `unsupported_profile` for every
> token but `bingbot` and `adidxbot`. It no longer bounds the library:
>
> - `Policy::EvaluateToken` MUST accept every product token in RFC 9309
>   section 2.2.1's grammar, `1*(ALPHA / "-" / "_")`, and MUST return
>   `unsupported_profile`, with no decision and no selection, for any other
>   byte string (empty, `*`, a digit, `/`, a space, a NUL, a non-ASCII or
>   invalid UTF-8 byte).
> - Through it, `bingbot` and `adidxbot`, under the same ASCII case folding,
>   MUST resolve to their frozen profiles below and give exactly `Evaluate`'s
>   result.
> - Every other in-grammar token MUST use the **generic token mode**: the
>   token's own group(s), compared on the whole value under ASCII case folding
>   and merged as for a profile, else the `*` group(s), else none
>   (`exact_else_wildcard`). It MUST NOT apply prefix, suffix, version,
>   substring or family matching, any historical alias, or any widening a
>   future profile revision adds. It is graded `project_behavior`, not Bing
>   evidence, and is bound by `corpus/project_behavior/generic_token_selection.records`.
>
> The generic token mode is neither an alias nor an implicit cross-profile
> fallback: `msnbot` there selects only a group naming `msnbot`, never the
> Bingbot profile's groups.

> **Amendment 2026-12-05 (owner ruling of 2026-12-05; `BING-yhfmjkuj`, B2):
> the Bingbot suffix boundary.** The Bingbot table's token comparison rule is
> no longer "exact complete token". A `User-agent` value names the Bingbot
> profile when either:
>
> - the whole value equals `bingbot` under ASCII case folding, as before; or
> - its first seven bytes equal `bingbot` under ASCII case folding and the
>   eighth byte is `/` (0x2F), SP (0x20) or `*` (0x2A). Whatever follows that
>   byte is not read, and it may be nothing (`bingbot/`).
>
> No other byte is a boundary: HTAB, NUL, `-`, `_`, a letter, a digit and every
> non-ASCII or invalid UTF-8 byte are not. So `bingbotx`, `bingbot-mobile`,
> `bingbot2` and `bingbot` HTAB `2.0` name nothing, and nor does a value with
> anything before `bingbot` (`xbingbot/2.0`). The lexer has already trimmed
> OWS from both ends, so `bingbot` followed only by spaces is plain `bingbot`.
> A group named this way is a named group like any other: it merges with
> other named groups in document order, a stacked suffixed line shares the
> following records, and `*` is then not consulted. The routing is unchanged:
> `Evaluate` and `EvaluateToken` reach this table only for the token `bingbot`
> (any ASCII case).
>
> The AdIdxBot table and the generic token mode keep whole-value comparison.
> `adidxbot/2.0` does not name AdIdxBot, and in the generic mode `foo/1.0` does
> not name `foo`. The rule in the 2026-11-29 amendment above, that the generic
> mode MUST NOT apply "any widening a future profile revision adds", is the
> rule this amendment relies on.
>
> Labels. The three spellings the Tester read (`bingbot/2.0`, `bingbot 2.0`,
> `bingbot*`, the B2 bodies rl86 to rl88, served and submitted, two dates) are
> `tester_observed`. The generalization is `inferred`: any bytes after the
> boundary byte, the boundary byte with nothing after it, and ASCII case
> folding of the prefix. No cell measured AdIdxBot with a suffix. This changes
> `Policy::Evaluate`'s results for the Bingbot profile, so under section 5 the
> next release carries a new `bingbot` profile revision; this amendment makes
> no bump.

> **Amendment 2026-12-26 (owner ruling of the same day; `robotstxtr#127`),
> released in 0.5.0: a dot or a digit after the name.** In both recorded profiles a `User-agent` value
> also names the profile when it starts with the profile's name (`bingbot`,
> `adidxbot`) under ASCII case folding and the next byte is a dot (0x2E) or an
> ASCII digit (0x30 to 0x39). Whatever follows that byte is not read. So
> `bingbot2` and `bingbot.x` name Bingbot, `adidxbot2` and `adidxbot.x` name
> AdIdxBot, and the words "a digit", `bingbot2` and "keep whole-value
> comparison" (for the AdIdxBot table) in the amendment of 2026-12-05 above no
> longer hold. The rest of it does:
>
> - `/`, SP and `*` name Bingbot only. `adidxbot/2.0` still does not name
>   AdIdxBot, because no Tester cell has put one of those bytes after its name.
> - No other byte is a boundary: HTAB, NUL, `-`, `_`, `:`, a letter and every
>   non-ASCII byte are not. A name cut short (`bingbo`, `adidx`) names nothing.
> - The generic token mode keeps whole-value comparison.
> - A group named this way is a named group like any other, so Bingbot does not
>   consult `*` beside it.
>
> Labels. `bingbot2`, `bingbot.x`, `adidxbot2`, `adidxbot.x` and the three cut
> names of each profile are `tester_observed`, on two dates (2026-12-12 and
> 2026-12-16;
> `corpus/observations/{bingbot,adidxbot}-ua-name-forms{,-rep}-v1/`). `inferred`:
> the nine digits other than `2`, any other bytes after the boundary byte, the
> boundary byte with nothing after it, and the case folding of the name in these
> forms. `Policy::Evaluate`'s results change for both profiles, so under
> section 5 the next release carries new `bingbot` and `adidxbot` profile
> revisions; this amendment makes no bump.

The canonical profile spelling is for API and reporting; the `AdIdxbot` UI
label is mapped in evidence records to public profile `AdIdxBot`. That mapping
does not assert that the label is a robots product token.

Each frozen semantic profile revision contains an ordered group-selection
table with exactly:

- accepted complete group tokens at each tier;
- token comparison rule;
- whether all groups at the chosen tier merge or only one contributes;
- whether stacked User-agent declarations share following access records;
- whether and when wildcard groups are a fallback; and
- the outcome when no tier is present.

No generic “most specific token” algorithm, substring matching, or implicit
cross-profile fallback exists. (The boundary bytes of the 2026-12-05 and
2026-12-26 amendments above are a fixed prefix-and-boundary-byte rule in each
profile's table, evidenced for that profile. It is not substring matching.) The
exact two tables are release evidence slots
in section 17. Parser structure supports multiple groups and stacked agents,
but the tables alone determine which retained access records are candidates.

## 9. Scanner, lexer, and parser IR

The implementation keeps these internal stages independently testable:

```text
physical byte scanner
  -> line lexer and record classifier
  -> loss-preserving parser/group IR
  -> built-in profile selector
  -> pattern compiler and matcher
  -> winner selector
  -> owning public decision and metadata
```

The IR is private and may change without source compatibility, but it MUST
retain physical order, original parsed value bytes, source locations, group
identity, and record classification needed by the frozen semantic profiles.

### 9.1 Physical lines and opaque bytes

The body is an opaque, length-aware byte sequence:

- scanning searches for LF (`0A`);
- CR immediately before LF forms one CRLF terminator;
- terminator bytes are excluded from line payload;
- bare CR, NUL, a UTF-8 BOM, invalid UTF-8, and every other byte remain payload;
- the parser never decodes, validates, replaces, or normalizes Unicode and
  never strips a BOM (the §10 amendment of 2026-12-03, `BING-yhfmjkuj`,
  keeps this: it drops rules by raw byte pairs, without decoding);
- an empty body has zero lines;
- a terminal line ending creates no synthetic extra line;
- consecutive endings create intervening empty lines; and
- a nonempty final suffix is a final unterminated line.

Lines, byte columns, and absolute byte offsets are one-based, one-based, and
zero-based respectively. These rules are project behavior because the tester
editor cannot establish arbitrary byte identity.

**Amendment, 2026-12-03 (`BING-yhfmjkuj`): CR ends a line.** The owner's
ruling of 2026-11-27, recorded in `docs/DECISIONS.md` on 2026-12-02
(`BING-mabpuxza`), replaces the first bullet above, the words "bare CR" in
the fourth, and §7's "excluding LF or CRLF" in the physical-line limit (now
"excluding its terminator (CR, LF or CR LF)"). The list above is kept as the
0.1.0 reading. From this amendment:

- scanning searches for CR (`0D`) and LF (`0A`);
- a lone CR, a lone LF, and a CR immediately followed by LF each form one
  terminator, so CR CR LF is two line ends with an empty line between them;
- NUL, a UTF-8 BOM, invalid UTF-8, and every byte other than CR and LF remain
  payload; and
- the other bullets stand, a final CR counting as a terminal line ending.

Each form carries its evidence label, and no expectation or grade is written
for it (§4.1 has no tier for these labels):

| Form | Label |
| --- | --- |
| CR CR LF, Bingbot | observed, crawler tier, reviewed (rl65; the limit is in the 2026-12-02 entry) |
| lone CR, Bingbot | RFC 9309 default (RFC 9309 §2.2: EOL is CR, LF or CR LF) |
| either form, AdIdxBot | inferred from Bingbot |

Each is revised if crawler evidence disagrees. This changes the grammar
contract and `Policy::Evaluate`'s results, so under §5 the next release
carries a new contract revision and new `bingbot` and `adidxbot` profile
revisions; this amendment makes neither bump.

`Policy::inventory()` (section 6.2, amendment of 2026-12-04, BING-wkcgovqr)
reports lines and byte offsets under these rules, as the evaluator's
`RuleMatch::line`, `SelectedGroup` lines and diagnostics do.

### 9.2 Lexical grammar

Only ASCII space (`20`) and horizontal tab (`09`) are optional whitespace.
After removing a comment beginning at the first `#` byte, a nonblank line is
classified using:

```text
OWS field-name OWS ":" OWS field-value OWS
```

Trailing OWS is removed from the parsed value; other value bytes are retained.
Field names use locale-independent ASCII case folding and must exactly equal
`user-agent`, `allow`, `disallow`, `sitemap`, or `crawl-delay`. A missing colon,
empty field name, unknown field, or non-ASCII name is classified and diagnosed
but has no access or metadata effect in contract v2. Evidence that Bing accepts
one of these forms may justify a later parser revision; it does not mutate this
grammar implicitly. The one exception is a grouping effect, adopted explicitly
by the owner's rulings of 2026-12-03 (`BING-kjkthrqi`) and 2026-12-25
(`robotstxtr#76`): some colon-less lines of two or more tokens end a stacked
User-agent run (§9.3 rule 2a); such a line still has no access or metadata
effect of its own.

**Amendment 2026-12-19 (`BING-mfliihud`), released in 0.4.0.** The
`bingbot` and `adidxbot` profiles also obey the exact forms listed in
§9.2.4, each only on the profile the tester was seen to obey it on. Everything
above stands for every other name, for every other capitalization of those
names, and for the generic token mode. Prefix and suffix matching stay out, but for
the one form of the amendment of 2027-01-01 in §9.2.4: an access name with a path
after it, before the first colon.

This project grammar deliberately does not accept arbitrary Unicode space,
vertical whitespace, prefix/suffix field-name matching (but for the form of the
amendment just above), multiple fields per line, or backslash escapes.

#### 9.2.1 Field-name tolerance in the Bing tester — evidenced lower bound

> **Amendment 2026-12-12 (`BING-rmlmuqxr`).** The library now obeys the eight
> enforced names of this subsection on the `bingbot` profile (§9.2.4). Where the
> text below says that contract v2 is unchanged, that the library ignores all
> eleven candidates, or that the eight are a compatibility nonclaim, it is the
> record as of 2026-08-09. The evidence and the "lower bound" reading stand: no
> prefix rule is implemented.

The exact-equality rule above is a **project grammar choice, not a measurement of
the tester.** The tester was probed on this point and is more permissive, in a
specific shape, and that divergence is recorded here rather than repaired.

Thirty units over eleven candidate `Disallow`-position field names, captured
2026-07-30 and replicated 2026-08-05 (30/30 concordant, and byte-identical on the
cited line), observation sets `corpus/observations/bingbot-unknown-field-tolerance{,-rep}-v1`:

| enforced as an access record | inert |
| --- | --- |
| `Disalow:` `Disallowed:` `Disalowed:` `Disallawx:` `Dissallow:` `Dissalow:` `Diasllow:` `Disallaw:` | `Disallo:` `X-Disallow:` `Foobar:` |

Each enforced candidate was attributed to its own physical line, never a
neighbour. Enforcement did **not** end the record: in every cell carrying
continuation controls, the rules after the candidate line and after a following
`User-agent` line both still bound. So a tolerated field name behaves as a rule
within its group, not as a group boundary under §9.3.

**The shape is a prefix match over a small set of stems, not an alias list.**
`Disallawx:` is not a plausible curated alias and is explained only as an
extension of a stem; the truncation `Disallo:`, one byte shorter than the
canonical name, is inert. Extensions accepted and truncations rejected is the
asymmetry prefix matching predicts, and it is the asymmetry that edit-distance
and repeated-letter-collapse rules do not.

**This is a lower bound and nothing more.** Eleven names on one property do not
establish which stems the tester accepts, and a prefix rule makes the accepted
set unbounded above, so no finite probe at any radius can enumerate it. §9.2
therefore makes **no claim** that the enforced set is exactly these eight or that
the stem set is closed.

**What an inert cell does and does not establish** (adjudicated 2026-08-09,
`BING-wqhshuck`; this replaces an earlier, weaker sentence here). The three inert
cells establish that the candidate field name was **not honored as a `Disallow`
rule**. *Recognized but did not match* is excluded by construction: each
candidate line's value is its own probed target plus a `$` end-anchor, so an
honored rule would match that target and nothing else, and the identically built
canonical `Disallow:` on line 2 of the same body binds on both dates. They do
**not** separate the mechanism — line dropped at parse versus retained but
inert — and because the tester never attributes an allow, no cell carries a
rejection with attribution. Recorded as **not enforced**, never as rejected.

**Contract v2 is unchanged by this subsection.** Field names must still exactly
equal one of the five canonical names, prefix/suffix field-name matching remains
outside this grammar, and no matcher change is authorized by this evidence.
`robotstxtbing` accordingly ignores all eleven candidates and diverges from the
tester on the eight enforced ones; those eight are carried as a **compatibility
nonclaim** and appear in `paper/tables/e05-fidelity-exceptions.csv` as
`fidelity=differs`. Narrowing the divergence is a separate, owner-adjudicated
parser revision, not an implication of this record.

First-`#` comment removal is frozen project grammar, including when `#` occurs
mid-value; a literal hash must be represented by other bytes such as `%23`.
The parser-recovery evidence gate may support or narrow a Bing compatibility
claim for exact comment fixtures, but cannot change this tokenization within
contract v2. Contrary Bing evidence requires an explicit later parser revision
or a compatibility nonclaim.

#### 9.2.2 Line layout and the User-agent position — the divergence has no fixed direction

> **Amendment 2026-12-12 (`BING-rmlmuqxr`).** `field-suffix`
> (`Disallow-extra:`) and `ua-space-hyphen` (`User agent:`) now conform on both
> profiles (§9.2.4). The boundary argument below asked what a rule would have to
> invent; nothing is invented, because only the observed spellings are obeyed.
> `no-colon` still diverges and waits for `BING-mfliihud`. The counts below are
> the record as of that subsection's dates.

§9.2.1 recorded the tester's field-name tolerance in the `Disallow` position,
where the library's exact-equality rule always makes it **under**-block. The
native line-layout batch (`corpus/observations/bingbot-parser-line-layout{,-rep}-v1`
and the `adidxbot` pair; 42 units per date, captured 2026-08-06 and replicated
2026-08-07, 42/42 concordant on both the decision and attribution channels)
extends that record in two ways, and the second one changes how the whole
divergence has to be read.

**Three cells diverge; two are attributed, one is not.**

| cell | candidate line | tester | library | direction |
| --- | --- | --- | --- | --- |
| `no-colon` | `Disallow /pll-no-colon/candidate` | disallow, `Line: 3` | allow | under-blocks |
| `field-suffix` | `Disallow-extra: /pll-field-suffix/candidate` | disallow, `Line: 3` | allow | under-blocks |
| `ua-space-hyphen` | `User agent: Other` | allow | disallow, line 4 | **over-blocks** |

`ua-ows` (`  User-agent  :   Other  `) and `ua-tabs` (tab-decorated) agree with the
library on both dates. The library already accepts OWS around the field name and
the colon, so what diverges in `ua-space-hyphen` is the **field-name spelling**,
not line layout in general.

**The direction of the divergence is a property of the body, not of the policy.**
`ua-space-hyphen` places the candidate where honoring it *removes* a rule from
bingbot's group; §9.2.1's cells place the candidate where honoring it *adds* one.
A single exact-equality rule therefore produces under-blocking in some bodies and
over-blocking in others, and the Stage 2 batch below exhibits both inside one
capture on the same field name.

This observation does **not** support the disposition below, and it is recorded
here precisely so that it is not misread as doing so. What it establishes is
narrow: **"over-blocking is the safe direction" is not available as an argument
for any of these cells**, because for this policy there is no consistent
direction to be safe in. If anything it cuts the other way — a predictable
over-blocker is defensible, whereas a rule that under-blocks in one file and
over-blocks in another is arbitrarily wrong rather than conservatively wrong, and
that is a reason to repair rather than to record. The disposition rests on the
boundary argument at the end of this subsection, not on this paragraph.

**Mechanism, recorded separately and on weaker evidence.** The Stage 2 batch
`corpus/observations/bingbot-unknown-field-tolerance-s2-v1` (20 `bingbot` units,
captured and independently reviewed 2026-08-07, replicated 2026-08-09 in
`bingbot-unknown-field-tolerance-s2-rep-v1` under `BING-fgfnjdmr`; see
`docs/DECISIONS.md` 2026-11-23, `BING-hraozgxi`) puts the
byte-identical candidate `User agent: Other` in a group-header position built so
that recognition renders a *cited disallow*. It renders **disallow citing line 3**,
in a body where line 5's longer `Allow` would otherwise have won. The tester
therefore honors `User agent:` as a User-agent record and opens a group, which is
why the library — declining it and leaving the following rule inside bingbot's
group — over-blocks on `ua-space-hyphen`.

That mechanism is **two-date and is not load-bearing on anything in this
subsection.** §4.2 is not engaged, because no expectation is promoted here and the
disposition above stands unchanged if the mechanism were unknown. It is recorded
because §9.2.1 barred asserting it off an uncited allow, and it is now observed
with attribution rather than argued around.

**The disposition, and the one argument that carries it: a matcher must implement
a boundary, not a cell.** Each of the three is a divergence whose boundary is
unmeasured, so any repair would have to invent the unmeasured part —

- `no-colon` — a colon-less fallback needs a condition under which whitespace
  substitutes for the colon. Nothing in this evidence establishes an arity
  condition or any other. One cell cannot define the rule.
- `field-suffix` — §9.2.1 establishes the accepted set is a prefix match,
  unbounded above and not enumerable by any finite probe. Implementing it means
  choosing a cut-off with no evidence behind the choice.
- `ua-space-hyphen` — the User-agent register is mapped only in part:
  `User agent:` and `Useragent:` honored with attribution, `User_agent:` a bare
  allow and therefore **not established**. A repair would have to decide
  `User_agent:` with nothing to decide it on.

**Contract v2 is accordingly unchanged by this subsection.** A missing colon still
has no access effect, `Disallow-extra:` is still an unknown field, and
`User agent:` is still not a User-agent record. `robotstxtbing` diverges on all
three, carried as a **compatibility nonclaim** alongside §9.2.1's eight, and they
appear in `paper/tables/e05-fidelity-exceptions.csv` as `fidelity=differs`.

**What this subsection does not settle.** Eighteen of the twenty-four `differs`
rows in that table are this single policy — nine `field-name prefix register`,
four `User-agent field-name register`, two `Disallow field-name hyphen suffix`,
two `colon-less line layout`, one `Allow field-name register` — while library
fidelity fell 98.8 → 97.4 → 96.5 → 96.1. Only one of those steps was a decision
(§9.2.1, `BING-sdvcczbi`); the rest came from capture, each new divergent cell
absorbed under the standing nonclaim without a fresh adjudication. Absorption is
the correct local move each time, but it means the family grows by capture and by
default. Each nonclaim is sound cell by cell. Whether the accumulation is instead
evidence that §9.2's exact-equality rule is the wrong project grammar is a
question about the **policy**, and it is asked and answered in §9.2.3
(`BING-kfgblhjf`) rather than foreclosed here by a third consecutive nonclaim.
Narrowing any individual divergence likewise remains a separate parser revision.

#### 9.2.3 The exact-equality policy itself — kept, framed, and given a stopping condition

> **Amendment 2026-12-12 (`BING-rmlmuqxr`).** This policy was reopened under its
> own last paragraph: since the owner's principle of 2026-12-05
> (`docs/DECISIONS.md`, `BING-yhfmjkuj`) the library must match what the tester
> was observed to do. Equality stays the test, over a longer list: the five
> canonical names, plus the exact observed misspellings of §9.2.4. What this
> subsection says against a prefix register still holds, and none is
> implemented.

§9.2.2 left open whether the accumulation is evidence that §9.2 is the wrong
project grammar. It is not. **Exact-equality stays and the matcher is untouched.**
The full argument is in `docs/DECISIONS.md`, 2026-08-08 (second entry); the parts
that bind this document are below.

**Why a bounded tolerant register is not the fix.** The accepted set is a prefix
match, unbounded above (§9.2.1), and an unenforced candidate renders a bare
`Allowed` citing no line — so in the `User-agent` and `Allow` positions the
*rejecting* side of the register is structurally unmeasurable, not merely
unprobed. Any implementation invents its cut-off. And fitting the library to the
probed stems would drive `differs` to zero without moving the library closer to
the tester, by scoring it on the cells it was fitted to. The divergence would stop
being visible rather than shrink.

**The divergence is declared, not defective.** A `differs` row states that the
library did not reproduce the tester. It does **not** state that the library is
wrong. `paper/tables/e05-fidelity-exceptions.csv` carries a `declared_by` column
citing the subsection that adjudicated each divergence, and
`e04-library-fidelity.csv` reports declared and undecided divergences separately
under two rates. The gap between them is the size of the compatibility nonclaim.
A row acquires a citation only by adjudication; sharing a `known_as` label with a
declared row does not declare it.

**The sampling frame.** Bing's own register cannot be enumerated, but a claim
about it can be closed against an external frame. The frame is Google's hardcoded
register (`StartsWithIgnoreCase` against `disallow`, `dissallow`, `dissalow`,
`disalow`, `diasllow`, `disallaw`; `allow`; `user-agent`, `useragent`,
`user agent`; `sitemap`, `site-map`), which is finite and fixed outside this
project. **It is a sampling frame and never a prediction about Bing.** The claim
it supports is frame-relative in form — *of the names in Google's register, the
tester honored these; of names outside it put to the tester where non-enforcement
is readable, it honored none* — and every cell measured so far agrees in both
directions.

That claim **holds with one named gap** (adjudicated 2026-11-23, `BING-hraozgxi`,
`BING-cbjkxkmr`, and 2026-11-28, `BING-neevqmml`; this replaces earlier sentences
here that called Stage 2 and Stage 3 single-date, named two holes, and called the
claim not yet established). `Site-map:` is a named, bounded gap: never shown to
Bing and not captured, because its only readout is an analyzer that no capture
contract collects and that flags names the evaluator honors (`docs/DECISIONS.md`
2026-11-28, `BING-neevqmml`). Stage 2 and
Stage 3 were replicated 2026-08-09 (`BING-fgfnjdmr`, `BING-qpunvtcy`; 20/20 and
18/18 concordant) and Stage 4 on 2026-08-15 (`BING-lxsjbcdo`; 16/16), so §4.2 is
met for every other cell in the frame: 13 cells in the register, every one
honored (`Allow` and `Allowed` by contrast only), and 20 readable cells outside
it, none honored, all two-date (14 until Stage 4's six new names joined;
`docs/DECISIONS.md` 2026-11-28, `BING-lxsjbcdo`). `User_agent:` returned
uncited allows from the `User-agent` position and is permanently unreadable in
either direction — the one hole among the counted cells, not owed work (the
`User-agent`-position anchors are shape validators and are not counted;
`docs/DECISIONS.md` 2026-11-23, `BING-cbjkxkmr`). `Disambiguate:` is not a hole:
it sits in `Disallow` position, its value (a prefix rule with no `$`) covers its
own probed target, and its identically built control binds on both dates, so it
establishes non-binding (§9.2.1) and counts outside the register.

**What reopens this.** Not a cell count and not another divergent capture; by
§9.2.2's boundary argument those accumulate without bearing on the policy. Only a
**measured rejection with attribution** that bounds the register from above, which
would make a bounded register implementable for the first time, or a change in
this library's stated audience from implementing a declared grammar to maximising
Bing compatibility. Absent either, a new divergent cell is filed as undecided and
stays undecided until an adjudication cites itself against it.

#### 9.2.4 Observed misspelled names — obeyed exactly, per profile

Amended 2026-12-19 (owner decision, BING-mfliihud). Both named profiles
read these exact names after OWS trimming. The middle column also admits
the all-lower and all-upper forms of each entry. The last column admits
only the capitalization shown. No other case, prefix or suffix is inferred.

| directive | three capitalizations | one capitalization |
| --- | --- | --- |
| `Disallow` | `Disalow`, `Disallow-extra`, `Dissallow`, `Dissalow`, `Diasllow`, `Disallaw`, `Disallowed`, `Disalowed`, `Disallawx` | `DisallowAITraining`, `Disaloww` |
| `Allow` | `Allowed` | `Allowº` (UTF-8 U+00BA) |
| `User-agent` | `User agent`, `Useragent` | `User-agents` |

For colon-less lines after trimming and comment removal, both profiles
accept a slash-led path after `Disallow` separated by one space, one tab or
three spaces, and after `Disalow` or `Allow` separated by one space.
The exact line `User-agent Other` opens or joins a group. This does not
introduce a general whitespace grammar. Bare and slashless cases stay
unadopted. The five canonical colon-delimited names keep ASCII case folding.

**Amendment 2026-12-30 (owner ruling of the same day; `robotstxtr#173`), released in
0.6.0.** The
`bingbot` profile also reads the exact name `AllowAITraining` as `Allow`. Only
this capitalization counts. The `adidxbot` profile and the generic token mode
still read an unknown field. Evidence: `allow-training` and
`allow-training-outside` of `bingbot-directive-forms-v1`, the same on two dates
(2026-12-28 and 2026-12-29). Under `Disallow: /`, the line `AllowAITraining: /t/`
opens `/t/`, and `/outside` stays disallowed citing line 2. AdIdxBot and other
capitalizations have not been asked.

**Amendment 2027-01-01 (owner ruling of 2026-12-31; `robotstxtr#175`), released in
0.6.0: a colon inside the path.** In `Disallow /ignored:/target` the first colon stands inside the path. By
§9.2 the name is then `Disallow /ignored` and the value `/target`. Both named profiles
now read such a line as an access rule with that value. The condition is that the name
begins with one of these, directly followed by a space or a slash:

- `Allow` or `Disallow`, in any capitalization;
- a name the table above or the amendment of 2026-12-30 reads as `Allow` or
  `Disallow`, in the spelling and for the profile given there.

Nothing else of the name counts: not what follows the space or slash, and not how long
it is. The value is that of any `Name: value` line, and everything that holds for a
value holds for this one, its length in §10 included.

| line | URL | result |
| --- | --- | --- |
| `Disallow /ignored:/target` | `/target` | disallow |
| `Disallow /ignored:/target` | `/ignored:/target` | allow |
| `Disallow /a:/b:/c` | `/b:/c` | disallow |
| `Disallow /wiki/Special:Search` | `/wiki/Special:Search`, `/Search` | allow |
| `Foobar /ignored:/target` | `/target` | allow |

| what | label |
| --- | --- |
| the 34 units of `{bingbot,adidxbot}-colon-path-v1`: `*` groups and one unit in a group that names Bingbot, asked of Bingbot, and groups that name AdIdxBot | observed, Tester, two dates (2026-12-31 and 2027-01-01) |
| a unit asked in one kind of group, in the others; every other value, such as an empty one, one with a wildcard (also as its first byte, which matches as §9.3 says), or an index page (§10); every other text before the colon, such as one without a leading slash or with a non-ASCII byte; other names and capitalizations than `Disallow`, `Allow` and `Disalow`; more than one space; that the line ends a run of stacked `User-agent` lines, and all else that grouping (§9.3) does with a rule | inferred |
| a tab directly after the word; `User-agent`, `Sitemap` and `Crawl-delay` lines of this shape | not asked; an unknown field, as before |

The Tester cites no line for an allow, so the reading of `Allow` rests on a contrast.
The generic token mode still reads an unknown field.

See the 2026-12-14 through 2026-12-16 entries in docs/DECISIONS.md.
The Allow readings rest on contrasts with controls. Attribution of a
winning Allow to its source line is library behavior. No release expectation
is added by this amendment.

**Effects.**

- An obeyed line is an ordinary `Allow`, `Disallow` or `User-agent` record for that
  profile in everything that follows: grouping (§9.3), selection (§8), the
  inert set, matching and attribution (§10).
- For a profile that does not obey the name, and for the generic token mode, the
  canonical lexical classification is retained.
- The diagnostics do not depend on a profile: the line keeps
  its canonical diagnostic (unknown, non-ASCII name or missing colon), and an access rule that only a misspelled `User agent`
  line gives a group keeps `orphan_access_rule`. The tester's analyzer also
  reports an error on a `Disalow:` line it enforces.
- Sitemap and Crawl-delay records, with a Crawl-delay's group agents (§11.2),
  are read with the canonical names only.
- A listed access form counts toward the access-rule
  limit of §7 whichever profile obeys it, so no profile's reading can exceed it.

This changes the grammar, `Policy::Evaluate`'s results and the public surface
(§6.2), so under §5 the next release carries a new contract and parser revision
and new `bingbot` and `adidxbot` profile revisions. This subsection makes no
bump.

### 9.3 Access grouping

Grouping starts, merges, and splits access groups on recognized User-agent,
Allow, and Disallow records. Blank and comment-only records never affect
grouping, and malformed records affect it only through the colon-less case of
rule 2a and, as any other line does, by standing between a rule and the bare
`User-agent:` line of rule 3a. Recognized Sitemap and Crawl-delay records and unknown fields
cannot start, merge, or split a group, and cannot end a group that already holds
a retained access record — but a Sitemap, Crawl-delay, or unknown record
appearing between stacked User-agent records (after a User-agent, before this
group's first retained access record) **ends the stacked User-agent run**: see
rule 2a. This group-ending exception is the `BING-aosnpswm` resolution (Narrow
Option A, 2026-07-23; `docs/DECISIONS.md`): it aligns the contract with the
observed Bing tester and the RFC 9309 §2.2.1 literal reading, and is corroborated
cross-engine by Yandex. Blank and comment lines stay grouping-transparent (rule
5). Of the malformed lines, only a colon-less one with a second token, led by
`Crawl-delay` or by no directive name, ends the run (rule 2a, `BING-kjkthrqi`
and `robotstxtr#76`, owner rulings 2026-12-03 and 2026-12-25); every other
malformed line stays transparent, except between a rule and a bare `User-agent:`
line (rule 3a).

The state machine is:

1. A nonempty recognized User-agent starts a group when none is open.
2. Consecutive recognized User-agent records before the first retained access
   record stack in that group. Blank and comment-only lines are transparent and
   do not interrupt this stacking.
2a. A recognized Sitemap or Crawl-delay record, or an unknown field, appearing
   after one or more User-agent records but before the group's first retained
   access record, ends the stacked User-agent run: the group is sealed with the
   agents accumulated so far, and the next recognized User-agent starts a new
   group. A colon-less line ends the run the same way when, without its comment,
   it has at least two tokens and the first is `Crawl-delay` or not a recognized
   directive name (`Crawl-delay 5`, `Foobar baz`). Tokens are separated by OWS
   (space or tab, §9.2) and by nothing else, so `Foobar`, `Disallow/x` and
   `Disallow<VT>/x` (a vertical tab) are lines of one token.
   "Recognized directive name" is the lexer's own key table, the one a
   `Name: value` line is classified by: an exact ASCII case-folded match on the
   token (`User-agent`, `Allow`, `Disallow`, `Sitemap`, `Crawl-delay`). Every
   other malformed line stays transparent: a colon-less line of one token,
   whatever the token (`Foobar`, `Crawl-delay`, a non-ASCII word); a longer
   colon-less line led by `User-agent`, `Allow`, `Disallow` or `Sitemap`
   (`Disallow x`); an empty-name line (`: baz`); and a non-ASCII-name line in
   the `Name: value` form. A colon-less line of two or more tokens led by a
   non-ASCII token or a BOM has an unrecognized first token and ends the run.
3. Once a retained Allow or Disallow record has occurred, the next recognized
   User-agent starts a new group.
3a. In the `bingbot` profile only: a bare `User-agent:` line ends the open group
   when it stands directly below an access record of that group that has a value,
   and every name of the group is `*`. Blank and comment-only lines between the two
   do not count (rule 5); any other line does. No group is open after it, so the access records below it are orphan data
   (rule 4) until the next nonempty User-agent record. Bare means that nothing
   follows the colon, not even a space or a comment. In every other position, in
   a group with any other name, for the `adidxbot` profile and in the generic
   token mode, a User-agent record without a value has no effect on grouping.
4. A recognized access record with no open nonempty User-agent group is orphan
   data: it is retained for diagnostics but never a matching candidate.
5. Blank lines and comments have no grouping effect.
6. Repeated tokens and repeated groups remain distinct in source order; the
   selected profile table decides contribution and merging.

**Adopted grouping resolution (rule 2a — `BING-aosnpswm`, Narrow Option A,
2026-07-23).** Rule 2a above adopts the observed Bing tester over the earlier
`google/robotstxt`-lenient default. The behavior sits in a three-way split:

- **RFC 9309 §2.2.1** groups *consecutive* `user-agent` lines and begins the rule
  section at the first non-`user-agent` line, so an intervening line ends the
  stack (the RFC-literal reading) — this is what rule 2a now encodes;
- **`google/robotstxt`** keeps the agents stacked across the intervening line —
  the lenient default the contract previously encoded (superseded);
- the **Bing tester** ends the stack, matching the RFC-literal reading.

Evidence (displayed-tester; both profiles render identically, so this is a
matcher-layer property, not a profile one): the metadata gate's
`crawl-delay-stacked` cell renders `allow` on two dates (2026-07-20 and
2026-07-23; the §4.2 two-date threshold is met) —
`corpus/observations/{bingbot,adidxbot}-metadata-v1/`. The `stacked-ctl-v1`
causation control isolates the cause: with no intervening line the agents stack
(`disallow`), while an intervening `Crawl-delay`, `Sitemap`, or unknown field
each ends the run (`allow`), and an intervening blank or comment stays
transparent (`disallow`, consistent with rule 5 and the RFC) —
`corpus/observations/{bingbot,adidxbot}-stacked-ctl-v1/`. The split is
corroborated cross-engine: Yandex ends the stack on the same directives (and,
stricter still, on blank/comment) — strictness ordering Google < Bing < Yandex
(`docs/PROPOSAL_STACKED_CRAWL_DELAY_GROUPING_2026-07-22.md`,
`docs/THREE_WAY_GOOGLE_BING_YANDEX_DIFFERENTIAL_MATRIX_2026-07-23.md`).

This is `tester_observed` evidence, which does not by itself establish
production-crawler behavior (§4.2; `docs/EVIDENCE_LIFECYCLE.md`); the contract
adopts it as the group-**formation** rule, but no `crawl-delay-stacked`
expectation is promoted — a group-formation observation is not a metadata
noninterference expectation. Full analysis and the A/B/C options record:
`docs/PROPOSAL_STACKED_CRAWL_DELAY_GROUPING_2026-07-22.md`.

**Malformed lines between stacked agents (rule 2a — `BING-kjkthrqi`, owner
ruling 2026-12-03).** Two deferred cells put a malformed line between
`User-agent: <profile>` and `User-agent: examplebot`, ahead of
`Disallow: /<cell>-page` on line 4. `stack-no-colon` (`Foobar baz`) renders
`allow`: the run ended, so the Disallow binds only `examplebot`.
`stack-empty-name` (`: baz`) renders `disallow` citing line 4: the line stayed
transparent. Both cells are `tester_observed`, on two dates (2026-11-30 and
2026-12-02) and for both profiles —
`corpus/observations/{bingbot,adidxbot}-deferred-cells-v1/` and
`{bingbot,adidxbot}-deferred-cells-rep-v1/`. The general boundary set then, "a
colon-less line ends the run when its first token is not a recognized directive
name" (replaced by the amendment of 2026-12-25 below), was an inferred
implementation policy, not an observation: the captured shape is equally
consistent with "every colon-less line ends the run" and with "the
tester reads `Foobar` as an unknown field".

**Amendment 2026-12-19 (BING-mfliihud, BING-mqqvdacp).** Apply §9.2.4
before rule 2a in the named profiles. Both `Disallow /x` and `Disalow /x`
bind and split stacked agent runs. The generic mode retains rule 2a.
Bare `Foobar` and `Crawl-delay 5` remain outside this access-form change.

**Amendment 2026-12-25 (`robotstxtr#76`, owner ruling of the same day), released
in 0.5.0.** The boundary of 2026-12-03 looked at the first token only. It ended
the run on a bare `Foobar` and kept it on `Crawl-delay 5`. The Tester does the
opposite on both, with one answer on two dates (2026-12-12 and 2026-12-16) and
for both profiles
(`corpus/observations/{bingbot,adidxbot}-stack-names{,-rep}-v1/`): under
`Foobar` the `Disallow` below still binds the profile (disallow citing line 4),
under `Crawl-delay 5` it does not (allow). Rule 2a now follows it. In every mode
the change is to grouping alone: `Crawl-delay 5` adds no `crawl_delays()` entry,
and both lines keep their `missing_colon` diagnostic.

What is observed is `Foobar`, `Foobar baz`, `Crawl-delay 5` and, as access rules
of the named profiles, `Disallow /x` and `Disalow /x`. The rest is an inferred
implementation policy:

- that every line of one token stays transparent. `Foobar` is the only such line
  the Tester was shown in this position;
- that `Crawl-delay` ends the run with any second token;
- that `Disallow x`, `Allow x`, `User-agent x` and `Sitemap x` do not. This is
  the boundary of 2026-12-03, kept because nothing was observed.

Why the Tester treats `Foobar` and `Foobar baz` differently is not known. That it
takes the space for a missing colon, so that `Foobar baz` and `Crawl-delay 5` are
records and `Foobar` is none, would fit all five lines. It is a guess, and
nothing in the library depends on it.

**Amendment 2026-12-30 (`robotstxtr#174`, owner ruling of the same day), released in
0.6.0: a bare
`User-agent:` line.** Rule 3a follows `empty-agent-a` and `empty-agent-b` of
`bingbot-directive-forms-v1`, the same on two dates (2026-12-28 and 2026-12-29):

```text
User-agent: *
Disallow: /a
User-agent:
Disallow: /b
```

`/a` is disallowed citing line 2, and `/b` is allowed. What is observed is this
one body. Inferred within the rule: another `Allow` or `Disallow` with a value as
the rule above the line, a form of §9.2.4 included; blank and comment-only lines
between the two; more than one `*` name; and the field name in another
capitalization or with OWS around it, which §9.2 reads as the same name. Not asked,
and so without effect as before: a bare line between two names or before the first
rule; one below a rule without a value, or with a `Crawl-delay` or any other line
between it and the rule; a space or a comment after the colon; `Useragent:` and `User agent:`; a group that names
the crawler or holds another name beside `*`; and AdIdxBot. The line keeps its
`empty_user_agent` diagnostic, and it gives the rules below it no
`orphan_access_rule`: the diagnostics, `sitemaps()` and `crawl_delays()` with their group agents follow
the canonical reading (§9.2.4).

An access value beginning with `/` is canonical. An empty value is inert (§10).
A nonempty value without a leading `/` is a match candidate, unless it holds a
member of the inert set (§10): it is compared as written, with no `/` implied, so `Disallow: *.pdf$` blocks `/x.pdf` and
`Disallow: x` blocks nothing, because every request target begins with `/`. Both
kinds are retained as classified records and generate diagnostics (corrected
2026-12-30, `robotstxtr#163`: this paragraph called both inert; no result
changes). Missing-colon and unknown records are not eligible for later semantic
reinterpretation in 0.1.

## 10. Pattern matching, winners, and attribution

The matcher is byte-oriented, iterative, and nonrecursive. It MUST NOT use
`std::regex`, locale collation, URL libraries, Unicode libraries, percent
decoding, or a backtracking matcher.

**Amendment, 2026-12-05 (`BING-yhfmjkuj`): `%HH` hex case.** When a pattern
is compiled, the two hex digits of each `%HH` triplet in the pattern are
upper-cased before the bytewise compare; the request target's triplets are
left as given, and nothing is decoded. So `Disallow: /%2e` matches `/%2E` and
not `/%2e`. This states the behavior the accepted `exp-spc-*-percent-hexcase-upper`
and `exp-sr2-*-percent-hexcase-indifferent` cells already bind; no result
changes.

For the literal/`*`/terminal-`$` language, the matcher places each literal
segment after a `*` at its leftmost occurrence at or after the current
position, greedily and without backtracking; a final segment followed by the
terminal `$` is instead placed as a suffix of the target. Matching one
candidate rule therefore takes worst-case
`O(pattern_bytes x request_target_bytes)` time, not linear time (adopted
2026-11-23, `BING-bziohhmb`; this replaces a linear-time requirement that the
0.1.0 matcher never met). The bound that holds is on byte comparisons: the
section 7 budget charges one unit per byte comparison across all candidate
rules of an evaluation, caps them at `kMaxMatcherWorkUnits`, and defines
`work_limit_exceeded` as the outcome when the cap is reached. Work the budget
does not charge (compilation, pre-comparison length checks, rules made only of
`*` and a terminal `$`) is bounded by the parse limits, as section 7 states.
No compiled pattern is stored in the policy: each evaluation compiles each
candidate rule's pattern into `O(pattern_bytes)` transient memory (a
`TokenEvaluator`, section 6.2, compiles them once and keeps them), and the
matching step itself uses `O(1)` scratch space per rule apart from the owning
returned result. Adversarial cases with many stars, long near-matches, and a
late failing literal MUST gate the budget bound: each terminates
deterministically with a defined match result or `work_limit_exceeded`, its
charge stays within `kMaxMatcherWorkUnits`, and an exhausted budget yields
`work_limit_exceeded`.

The supported internal pattern primitives are literal bytes, `*`, and a
terminal `$`. A semantic profile revision freezes:

- ordinary prefix and implicit-suffix behavior;
- whether each primitive is active and how nonterminal `$` is treated;
- query matching and literal/encoded metacharacter behavior;
- the exact specificity measure;
- Allow-versus-Disallow behavior at equal specificity; and
- the access effect of retained empty and missing-leading-slash records.

Only accepted profile cells may activate matching behavior. Google or RFC
normalization and winner rules are never defaults. A retained rule that uses a
primitive or noncanonical record class not active in the selected profile is
inert for that evaluation; it is not reinterpreted as a literal or another
rule. Inert rules are dropped from the candidate list before matching, so they
are never matched and charge nothing to the work budget.

**Amendment, 2026-12-03 (`BING-yhfmjkuj`): the measured inert set.** The
owner's ruling of 2026-12-03, recorded in `docs/DECISIONS.md` the same day,
replaces the narrow rule of 2026-11-15 and the 2026-08-08 "No matcher change"
adjudication. A retained `Allow` or `Disallow` record is inert, in both
profiles and in the generic token mode, when its value contains anywhere the
UTF-8 encoding of a member of this set:

- C1: U+0081, U+008D, U+008F, U+0090, U+009D;
- U+00A0 through U+00FF; and
- combining marks: U+0301, U+0304, U+0305, U+0308, U+030A, U+0327.

The test reads raw bytes. A value is inert when it holds one of the byte pairs
`C2 81`, `C2 8D`, `C2 8F`, `C2 90`, `C2 9D`, `C2 A0`-`C2 BF`, `C3 80`-`C3 BF`,
`CC 81`, `CC 84`, `CC 85`, `CC 88`, `CC 8A` or `CC A7`. `C2`, `C3` and `CC`
are never UTF-8 continuation bytes, so such a pair is exactly a well-formed
encoding of a member. Nothing is decoded, and §9.1 and the first paragraph of
this section still hold. Malformed UTF-8 is ordinary bytes: a lone `E9` or
`A0`, `C3 28`, a trailing `C3`, and the overlong forms `C1 A9` and
`E0 82 A9` match as written. A well-formed member after a stray byte
(`E0 C2 A9`) still makes the value inert. U+0080 and every other code point,
U+0100 and above included, match as ordinary bytes. The set applies to
`Allow` and `Disallow` values only; `User-agent`, `Sitemap` and `Crawl-delay`
values are read as before. A dropped member rule emits no diagnostic, unlike
an empty value, which emits `empty_access_rule`: the Tester reported 0 errors
and 0 warnings for these rules, and no `DiagnosticCode` is added. Like every
inert rule, these are dropped before matching and charge nothing to the work
budget. As an empty value does, a dropped member rule still ends a stacked
`User-agent` run and keeps its group selected, so `*` is not consulted
(inferred from empty-value semantics: no Tester cell separates a dropped rule
from an absent one).

Each form carries its evidence label, and no expectation or grade is written
for it (§4.1 has no tier for these labels):

| Form | Label |
| --- | --- |
| `Disallow`, literal member: the 5 C1, 8 of U+00A0-U+00FF and 6 combining members sampled, and the 5 inert mid-rule units, both profiles | observed, Tester, two dates |
| `Disallow`, literal member: the other 88 of U+00A0-U+00FF, both profiles | observed, Tester, single date (owner exception under §4.2, below) |
| U+0080 binds, both profiles | observed, Tester, two dates; URL Inspection's Live URL read it as not blocked (a finding, `docs/DECISIONS.md`) |
| `Allow` with a member; a member in a rule with `*` or a terminal `$` | inferred (for `$`: the p20 cells `/p20/nfc/é$` and `/p20/nfd/é$` of `unicode-v1` and its replication, both profiles, agree) |
| generic token mode | inferred |
| a dropped member rule ends a stacked `User-agent` run and keeps its group selected | inferred from empty-value semantics (no Tester cell separates a dropped rule from an absent one) |

The 88 single-date members are an owner-approved exception under §4.2. Weaker
basis: one reviewed Tester date per profile. Rationale: the 51-unit sample of
each profile was re-captured on a later date and agreed 102 of 102. The
Tester reading binds U+0080; Live URL, which percent-encodes the target as a
crawler must, read it as not blocked, so a crawler's behavior may differ for
every non-ASCII rule. Each label is revised if crawler evidence disagrees.
This changes `Policy::Evaluate`'s results, so under §5 the next release
carries new `bingbot` and `adidxbot` profile revisions; this amendment makes
no bump.

**Amendment 2026-12-26 (owner ruling of the same day; `robotstxtr#127`),
released in 0.5.0: three more members.** The measured inert set also holds U+0110 (`Đ`), U+2019 (`’`) and
U+20AC (`€`), so a value is also inert when it holds the bytes `C4 90`,
`E2 80 99` or `E2 82 AC`. `C4` and `E2` are never UTF-8 continuation bytes, so
here too such a sequence is exactly a well-formed encoding of a member; cut short
(`E2 82`) or overlong (`F0 82 82 AC`) it is ordinary bytes. Everything else in
the amendment of 2026-12-03 holds for the three as well: both profiles and the
generic token mode, `Allow` and `Disallow` values only, no diagnostic, and the
effect on grouping. Every code point outside the set still matches as ordinary
bytes, U+20AD next to `€` included, which the Tester matched.

| Form | Label |
| --- | --- |
| `Disallow` with a literal U+0110, U+2019 or U+20AC, both profiles | observed, Tester, two dates (2026-12-12 and 2026-12-16; `corpus/observations/{bingbot,adidxbot}-cp1252-target{,-rep}-v1/`) |
| `Allow` with one; one in a rule with `*` or a terminal `$`; generic token mode; the effect on grouping | inferred, as above |

Not adopted, by the same ruling: three more cells of that plan, in which a rule
with `Ā` matched `A`, a rule with `A` matched `Ā`, and a rule with `é` matched
`%E9`. They fit a conversion to Windows-1252, and they do not show which side it
changes, nor what other characters it covers. The library answers them
differently, and `paper/tables/e05-fidelity-exceptions.csv` lists them. A plan of
their own comes first.

**Amendment 2026-12-31 (owner ruling of the same day; `robotstxtr#81`), released in
0.6.0: an index
`Allow` opens its directory.** In the `bingbot` and `adidxbot` profiles, when the
part of an `Allow` value from its last `/` on starts with the bytes `/index.htm`,
the line also counts as a second `Allow`. The value of that one is everything up to
and including that `/`, followed by a terminal `$`, and its specificity is its own
length. So `Allow: /d/index.html` is also `Allow: /d/$`, of 4 bytes, and
`Allow: /index.html` is also `Allow: /$`, of 2.

- The comparison is bytewise: no case folding, no percent-decoding. A `?`, `*` or
  `$` before that `/` is a byte like any other, and the second value is compiled as
  every value is, so a `*` in it is a wildcard and a `$` before its end a literal.
- The line's own value keeps its reading and its rank. A `Disallow` has no second
  value, and an inert line gives none.
- The line is matched once. When its own value does not match, that also tells whether
  the second one does; when it does match, it is the longer of the two and the second
  does not matter. The one comparison this adds, of the bytes up to that `/`, is not charged to the work
  budget; for all lines together it reads no more bytes than the body has. So no
  evaluation reaches `work_limit_exceeded` because of a second value, and a
  `TokenEvaluator` keeps one pattern for the line.
- The limit on access rules (§7) counts lines, so the line is one rule there, and one
  in the inventory that lists it as a rule (§6.2). No diagnostic is added.
- `matched_rule` names the line, its value as written, whichever of the two values
  decides. Ties are resolved as for any two rules: an `Allow` beats a `Disallow` of
  the same length, and of two `Allow` values of the same length the earlier line is
  named.
- The generic token mode reads the line as written only. No name but the two
  crawlers' was asked.

| Form | Label |
| --- | --- |
| the 77 units of `{bingbot,adidxbot}-index-form-v1` and `{bingbot,adidxbot}-index-rule-v1`, in groups that name Bingbot, `*` groups asked of Bingbot and groups that name AdIdxBot | observed, Tester, two dates each (2026-12-28 and 2026-12-29; 2026-12-30 and 2026-12-31) |
| every other value of that shape; a unit asked in one kind of group, in the others; `AllowAITraining` (§9.2.4) as the `Allow` | inferred |

The Tester cites no line for an allow, so the second value is inferred from which
URLs are allowed, and which rival rules win. `docs/DECISIONS.md` lists what was not
asked. This changes `Policy::Evaluate`'s results, so under §5 the next release
carries new `bingbot` and `adidxbot` profile revisions; this amendment makes no bump.

After semantic comparison identifies multiple completely equivalent winners
with the same rule type, parsed value, specificity, and access outcome, the
earliest physical line is returned as `matched_rule`. This final attribution is
deterministic `project_behavior`; it does not claim the Bing UI chose that
duplicate. If Allow and Disallow tie or patterns differ, the profile's accepted
winner rule resolves the decision before this reporting tie-break applies.

The tester need not display a winning line for the library to report its own
winner. Evidence must establish the access semantics; the compiled algorithm
and earliest-equivalent reporting rule establish the owning `RuleMatch`.

## 11. Metadata contract

Metadata is parsed in parallel with access grouping and never changes an
access group or access decision.

### 11.1 Sitemap

```cpp
struct SitemapEntry {
  std::string value;
  std::size_t line;
};
```

A recognized `Sitemap` with a nonempty parsed value produces one global entry
wherever it occurs. Entries preserve source order and duplicates. Empty values
are diagnosed and omitted because `SitemapEntry` represents only a usable
opaque location and has no validity-status field. Values are opaque bytes; the
library does not parse, resolve, validate, canonicalize, fetch, or deduplicate
URLs. This canonical subset is project parser behavior backed as a Bing
compatibility claim only by the dated source mapped in the release manifest.

### 11.2 Crawl-delay

```cpp
enum class CrawlDelayValueStatus { parsed, empty, invalid, overflow };

struct AgentReference {
  std::string value;
  std::size_t line;
};

struct CrawlDelayEntry {
  std::string raw_value;
  std::optional<std::uint32_t> seconds;
  CrawlDelayValueStatus value_status;
  AgentList group_agents;
  std::size_t line;
};
```

> **Amendment 2026-12-26 (`robotstxtr#129`): one list per group.**
> `group_agents` was a `std::vector<AgentReference>`, a copy per entry. It is now
> an `AgentList`: a read-only list that copies share, so all entries of a group
> hold its names once. It has a vector's reading members (`size`, `empty`,
> `operator[]`, `front`, `back`, `begin`, `end`), takes a vector, and gives one
> with `items()`. The names, their order and their lines do not change.

Every recognized Crawl-delay record produces one entry. `raw_value` is the
parsed value after lexical OWS/comment handling. `parsed` requires one or more
ASCII decimal digits and a value representable by `uint32_t`; leading zeroes
are accepted and preserved only in `raw_value`. Signs, decimal points,
exponents, internal whitespace, and other bytes are invalid.

`group_agents` contains the stacked User-agent declarations of the access group
the Crawl-delay belongs to, with their source spelling and lines. It is empty for
an unscoped record. A Crawl-delay after the group's first retained access record
is ordinary within-group metadata scoped to that group's agents. A Crawl-delay
appearing between stacked User-agent records — before any retained access record —
instead **ends** the stacked run under §9.3 rule 2a: its `group_agents` is exactly
the User-agent records that precede it and that it terminates, and a following
User-agent begins a separate group. In both cases the agents are fixed by the time
the Crawl-delay line is classified, so the parser snapshots `group_agents` at that
line.

The parser preserves duplicates, invalid values, zero, and values above 20.
Unlike Sitemap, Crawl-delay retains empty and invalid entries because its public
value has an explicit status and exists to preserve scheduling metadata without
selecting or enforcing it.
The documented Bingbot range of 1 through 20 is evidence metadata, not parser
validity and not scheduler enforcement. The library does not select an
effective value or claim that AdIdxBot shares Bingbot scheduling behavior.

## 12. Diagnostics

```cpp
enum class DiagnosticSeverity { note, warning };

enum class DiagnosticCode {
  unknown_directive,
  missing_colon,
  empty_field_name,
  non_ascii_field_name,
  empty_user_agent,
  orphan_access_rule,
  empty_access_rule,
  access_value_missing_slash,
  empty_sitemap,
  empty_crawl_delay,
  invalid_crawl_delay,
  crawl_delay_overflow,
  body_limit_exceeded,
  line_length_limit_exceeded,
  record_limit_exceeded,
  rule_limit_exceeded,
};

struct SourceLocation {
  std::size_t line;
  std::size_t byte_column;
  std::size_t byte_offset;
  std::size_t byte_length;
};

struct Diagnostic {
  DiagnosticCode code;
  DiagnosticSeverity severity;
  SourceLocation location;
  std::string detail;
};
```

Codes, severities, and locations are stable within contract v2. The exhaustive
severity mapping is:

| Diagnostic code | Severity |
| --- | --- |
| `unknown_directive` | `note` |
| `missing_colon` | `warning` |
| `empty_field_name` | `warning` |
| `non_ascii_field_name` | `warning` |
| `empty_user_agent` | `warning` |
| `orphan_access_rule` | `warning` |
| `empty_access_rule` | `warning` |
| `access_value_missing_slash` | `warning` |
| `empty_sitemap` | `warning` |
| `empty_crawl_delay` | `warning` |
| `invalid_crawl_delay` | `warning` |
| `crawl_delay_overflow` | `warning` |
| `body_limit_exceeded` | `warning` |
| `line_length_limit_exceeded` | `warning` |
| `record_limit_exceeded` | `warning` |
| `rule_limit_exceeded` | `warning` |

Wording is owning project text, is not copied from the tester UI, and is not
stable before 1.0. Diagnostics are explanatory and never an access verdict.

Diagnostics are emitted in physical source order without deduplication. On a
parse-limit failure, diagnostics for completely classified earlier lines are
retained and the single terminal limit diagnostic is last.

For a missing token there is a zero-length location at the byte position where
it was expected. A whole-body limit diagnostic starts at line 1, column 1,
offset 0 and spans zero bytes. Exact location vectors are release-gating.

The parse inventory (section 6.2, amendment of 2026-12-04, BING-wkcgovqr)
carries no diagnostics: they stay in `ParseResult::diagnostics`, whose lines
use the same numbering as the inventory's.

## 13. Request-target contract

`request_target` is the original origin-form request target:

- it is nonempty and begins with `/`;
- it contains the query delimiter and query bytes when present; and
- it contains no `#` fragment delimiter.

Empty, non-slash-prefixed, or fragment-containing input returns
`invalid_request_target`. An over-limit otherwise valid target returns
`request_target_limit_exceeded`. Absolute-form URLs are invalid.

Evaluation validation order is fixed: resolve `product_token`, validate target
shape, check target size, then match the candidate rules under one fresh
`kMaxMatcherWorkUnits` budget charged per byte comparison (section 7). Thus an
unsupported profile wins over a simultaneously invalid target; an invalid
target wins over its size; and no matcher work occurs for any earlier status.

> **Amendment 2026-11-29 (maintainer decision A, 2026-11-28; BING-qbleilcu).**
> `Policy::EvaluateToken` MUST follow the same
> order. Its first step is the RFC 9309 grammar screen, then the resolution of
> section 8 (a recorded profile, else the generic token mode), so a token
> outside the grammar wins over a simultaneously invalid target. No selection
> is reported for any status but `evaluated`.

The evaluator compares the supplied bytes. It does not percent-decode,
re-encode, Unicode-normalize, case-fold, resolve dot segments, strip a query,
or parse a URL. Byte transparency is project behavior where tester transport
does not establish equivalence. Accepted expectations may describe how Bing
behaves for exact tester-preserved target forms, but cannot cause this layer to
silently transform caller input.

## 14. Determinism, concurrency, and security properties

Parsing and evaluation use no network, filesystem, clock, locale, environment,
randomness, or mutable process-global state. Identical explicit inputs under
one released revision produce equivalent statuses, decisions, matched rules,
metadata, and diagnostic codes/locations.

Concurrent read-only calls to `Evaluate`, `sitemaps`, and `crawl_delays` on the
same non-moved-from policy are safe without caller locking. The implementation
performs no lazy mutation after `Parse` returns.

All size arithmetic is checked. Scanner, parser, pattern compiler, and matcher
must be safe for every byte value and every input up to the public limits.
The memory and time of `Parse` grow in step with the size of the body. A blank or
comment-only line leaves no record, so it costs its own bytes and nothing more
(`robotstxtr#153`).
The matcher satisfies the section 10 bounds:
`O(pattern_bytes x request_target_bytes)` worst-case time per rule; byte
comparisons capped at `kMaxMatcherWorkUnits` per evaluation, with
`work_limit_exceeded` beyond the cap and the uncharged work bounded by the
parse limits; `O(pattern_bytes)` memory to compile each candidate pattern,
transient except in a `TokenEvaluator` (section 6.2); and `O(1)` matching scratch space per rule. Fuzzing and sanitizers
supplement deterministic corpus and adversarial complexity tests but do not
replace them. No diagnostic includes caller data beyond the relevant parsed
field unless the caller explicitly formats the returned owning value.

## 15. Corpus, calibration, and offline conformance

This repository uses:

```text
evidence/sources/          dated primary-source records and paraphrases
corpus/bodies/             exact byte fixtures
corpus/plans/              frozen probe questions and submission units
corpus/observations/       append-only raw/reviewed tester records
corpus/expectations/       candidate/accepted/superseded expectations
corpus/project_behavior/   non-Bing engineering vectors
releases/                  immutable release manifests
docs/                      adjudications, coverage, and differentials
```

Schemas and documentation are mechanically synchronized. Live corpus inventory
and frozen release manifest are separate artifacts.

Before semantic probes, calibration on an approved neutral property records
authentication without credentials, property authorization, exact editor body
and hash, submitted and displayed URL, scheme/host restrictions, target
serialization, visible profile labels, terminal UI states, allow/deny and
winning-statement rendering, UI mutation, timestamps, and scrubbed screenshots.
Client rejection, transport normalization, analyzer rejection, timeout, and
evaluated allow/deny are distinct outcomes.

The normal offline gate covers:

- static and shared builds plus unit tests;
- installed-package downstream consumers;
- every accepted expectation and project-behavior vector;
- schema, manifest, and hash validation;
- repeated deterministic and concurrent evaluation;
- boundary, adversarial, fuzz-smoke, and sanitizer jobs;
- exported-header/package audits;
- source, license, and provenance audits; and
- repository-safety checks rejecting secrets, browser profiles, account data,
  accidental large blobs, dependencies, and build outputs.

Live tester access is never part of normal build, CI, or release verification.

## 16. robotstxtr integration contract

`robotstxtbing` does not change the accepted separation between neutral
acquisition, fetch/status policy, matcher backend, robots product token, and
HTTP User-Agent. Bing fetch/status policy remains `documentation_gap`; matcher
availability never relabels an RFC or application policy as Bing.

The backend requires `robotstxtr.engine-aware/v2` because the current v1
matcher status cannot losslessly represent all core outcomes. The v2 matcher
status set must include:

```text
evaluated
not_needed
not_evaluated
capability_unavailable
invalid_request_target
unsupported_profile
matcher_input_limit_exceeded
matcher_work_limit_exceeded
```

The adapter maps both parse-limit and request-target-limit outcomes to
`matcher_input_limit_exceeded` with a separate stable reason and preserves the
exact sibling contract revision, semantic profile revision, configured core
limits, canonical public profile, product-token input, and optional decision.
It MUST NOT convert any absent core decision to allow or disallow.

The adapter owns absolute HTTP(S) URL parsing. It supplies `/` for an empty URL
path, appends the original encoded query including `?`, rejects fragments at
the core boundary, and neither decodes nor normalizes the derived target. The
conversion is independently tested with raw/encoded reserved bytes, Unicode,
empty path, query, and fragment cases.

The adapter pins a released archive and manifest hash, records license and
provenance, executes the sibling conformance corpus plus end-to-end facade
tests, and offers no Bing-to-Google fallback. Sitemap and Crawl-delay metadata
may be carried in a versioned evidence table, but never in fields that imply an
access decision or scheduler action.

## 17. Remaining evidence gates — no open architecture

No compatibility-implementation issue may be created until the owner approves
sections 1–16 and each row below has either an accepted exact table or the
stated narrowing disposition. Evidence, calibration, and adjudication issues
exist to close these gates and may be created after architecture approval.
These are empirical release gates, not invitations for implementer judgment.

| Gate | Exact evidence needed | If evidence remains insufficient |
| --- | --- | --- |
| `BING-V2-BINGBOT-SELECTION` | Tier tokens/order, ASCII case behavior, stacked declarations, repeated same-tier groups, wildcard fallback, no-tier outcome | Remove unproved historical tiers; if ordinary exact/wildcard selection remains unresolved, 0.1.0 remains blocked. |
| `BING-V2-ADIDX-SELECTION` | Exact AdIdxBot group token(s), case behavior, stacked/repeated groups, wildcard fallback, no-tier outcome | 0.1.0 remains blocked; never infer it from Bingbot. |
| `BING-V2-ORDINARY-MATCH` | Ordinary prefix, implicit suffix, root, no-match default, and query controls for both profiles | 0.1.0 remains blocked. |
| `BING-V2-SPECIAL-MATCH` | `*`, terminal `$`, nonterminal/literal metacharacters, and encoded controls | Disable any unproved primitive and narrow the compatibility claim; no Google/RFC default. |
| `BING-V2-WINNER` | Specificity calculation, Allow/Disallow equal ties in both orders, differing patterns, and duplicate controls | Exclude unproved special-pattern competition; unresolved ordinary winner choice blocks 0.1.0. |
| `BING-V2-EMPTY-ACCESS` | Empty Allow and Disallow effects and attribution | Keep them inert project behavior and explicitly exclude those inputs from compatibility. |
| `BING-V2-PARSER-RECOVERY` | Representative Bing-affecting behavior for blank boundaries, canonical first-`#` comments, repeated groups, name case, OWS, orphan rules, empty values, and missing slash | Comment evidence may support or narrow the compatibility claim but never changes v2 tokenization. Otherwise ship only the canonical grammar; all retained noncanonical access records stay inert project behavior. |
| `BING-V2-METADATA-NONINTERFERENCE` | Canonical Sitemap and Crawl-delay fixtures prove no access-decision interference for both profiles | Preserve metadata but exclude placement/interference claims not directly documented or observed. |

The evidence program proceeds in that table order: calibration, selection,
ordinary matching, special matching, winner isolation, empty/recovery cases,
then metadata controls. Every unit includes a positive, negative, and stale-UI
control. Comparisons to RFC 9309 and pinned Google are frozen only after the
Bing question and exact fixture are defined.

## 18. Approval and release gates

Approval of this document means the architecture is complete; it does not
claim the evidence gates or implementation are complete. After architecture
approval, evidence/calibration issues may be created. Compatibility
implementation issues may be created only after the semantic tables they use
are accepted.

`robotstxtbing` 0.1.0 may ship only when:

- the owner explicitly approves this complete v2 contract;
- all shipped profile cells are documented or backed by accepted tester
  expectations and appear in the immutable release manifest;
- every other behavior is unsupported, deferred, or identified as
  `project_behavior`;
- both target profiles have independent selection, ordinary matching, and
  winner coverage; absence of either blocks 0.1.0 unless the owner first
  approves a product-scope amendment;
- no historical alias or unexposed crawler is accidentally accepted
  (amendment of 2026-11-29, maintainer decision A of 2026-11-28,
  BING-qbleilcu: this still holds for `Policy::Evaluate`; the generic token
  mode of `Policy::EvaluateToken` accepts such a token only as an ordinary
  `project_behavior` token, never as an alias of a profile);
- all public result, diagnostic, metadata, limit, ownership, and concurrency
  invariants pass;
- the offline build, install, consumer, corpus, manifest, provenance, license,
  sanitizer, and repository-safety gates pass; and
- release notes identify the evidence cutoff, exact revisions, supported
  profiles, project limits, and nonclaims.

The post-approval issue graph must keep evidence collection, expectation
adjudication, repository foundation, scanner/IR, profile selection, matcher,
public API/metadata, conformance/robustness, release audit, and robotstxtr v2
adapter work as atomic FP issues with evidence dependencies explicit. No
markdown task checklist substitutes for those issues, and no implementation is
authorized merely because this draft contains a plausible algorithm.

## 19. Primary-source inventory

These primary sources were accessed on 2026-07-17. Durable evidence records in
this repository must preserve access dates, relevant paraphrases, and
content hashes or archived captures where licensing permits.

- [Robots.txt tester](https://www4.bing.com/webmasters/help/robots-txt-tester-623520ca)
- [How to create a robots.txt file](https://www.bing.com/webmasters/help/how-to-create-a-robots-txt-file-cb7c31ec)
- [Which crawlers does Bing use?](https://www.bing.com/webmasters/help/which-crawlers-does-bing-use-8c184ec0)
- [How to report an issue with Bingbot](https://www.bing.com/webmasters/help/how-to-report-an-issue-with-bingbot-25c19802)
- [2008 joint REP announcement](https://blogs.bing.com/webmaster/June-2008/Robots-Exclusion-Protocol-joining-together-to-pro)
- [2012 Bingbot robots guidance](https://blogs.bing.com/webmaster/May-2012/To-crawl-or-not-to-crawl%2C-that-is-BingBot-s-questi)
- [2020 robots tester announcement](https://blogs.bing.com/webmaster/september-2020/Bing-Webmaster-Tools-makes-it-easy-to-edit-and-verify-your-robots-txt)
- [2020 production-parser statement](https://blogs.bing.com/webmaster/july-2020/Announcing-the-new-Bing-Webmaster-Tools-%28migration-complete%29)
