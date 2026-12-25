# Exact crawler behavior and an executable robots.txt reference

Design proposal · 14 December 2026 · For planning. Existing public contracts and accepted ADRs remain in force. This document supersedes the local discussion draft.

## What success means

**Reproduce each target parser's observable behavior exactly, including bugs, undocumented behavior and departures from standards.** A verified discrepancy is a research or implementation gap. Current coverage tells us where we have evidence. It sets no ceiling on fidelity.

Bing and Yandex are reverse-engineering projects. Their C++ parsers embody what we have learned from documentation, controlled Webmaster tester experiments and research with robots.txt files deployed on test sites. Continue that work wherever predictions and observations disagree. Google also gives us an executable source reference. Track the behavior of deployed crawlers separately wherever it can differ. The RFC reader answers a distinct question about the standard, including the choices it leaves open.

An engineer should be able to reproduce a disagreement offline, identify the smallest input change that flips it, inspect the evidence and run another implementation against the same examples. A maintainer should be able to replace an algorithm without rewriting that evidence.

Keep robotstxtr an R package. Borrow the portable contract, teaching examples and bulk vectors from the ipfacts proposal and the independent reference and performance tracks from rurl. Keep all work here. No port, separate repository or parser generator is required.

## Which behavior wins

Each versioned profile declares one primary target for its decisions. For a production crawler profile, use the named live crawler. For a user-initiated fetcher, identify the specific API or app. A tester replay names the tester, an upstream replay pins the source revision, and the RFC profile names the standard and its interpretation choices. Record the target in the coverage matrix. Preserve existing published behavior while mapping current profiles. A change of target requires a new profile version.

For example, suppose a tester blocks a path while repeated controlled runs establish that the crawler reads it. The production profile must predict allow. Keep the tester's disallow as a separate observation and report the disagreement. Score each result only against its declared target. Where the tester is our best evidence for a production prediction, label that prediction as inferred until confirmed. A gap against the primary target stays visible even if the package regression suite passes.

## What a passing test promises

Use one set of inputs with two independently scored kinds of assertion.

| Kind | Question | Example |
|---|---|---|
| External conformance | What does the cited target actually establish? | A tester returned allow for a particular token and URL. |
| Implementation regression | Does the package still explain and report the decision as intended? | A group ended here and no access rule won. |

Attach kind, source, revision or observation date, product surface, token and scope to each assertion, allowing shared defaults. A live result can support a verdict while the proposed mechanism remains an inference. Display that difference in the reference. Changing the mechanism can legitimately update regression expectations while all external tests stay green. A correct verdict with a wrong explanation must still fail the package's explanation tests.

| Subject | Evidence that can settle it | Limit |
|---|---|---|
| RFC reading | Clause, obligation strength, chosen interpretation and alternatives | Preserve the existing basis points when a choice affects the outcome |
| Google library | Differential replay against a separately built pinned upstream revision | A source match says nothing by itself about production fetch behavior |
| Bing or Yandex tester | Dated request, response, exact tested token and controls | A tester and a live crawler are different surfaces |
| Vendor documentation | Versioned statement of intended behavior | A conflict with a repeatable observation deserves a discriminating experiment |
| Live product | Dated observations for a named surface, with controls and repeats | Preserve inconclusive, conflicting and superseded observations |
| Package model | Explicit derivation, default, approximation or compatibility promise | Never elevate a local regression fixture into external evidence |

Scope evidence by assertion. A measured group binding, assumed target transform and borrowed matcher can all contribute to one prediction. Show these separately. Keep the package's decision distinct from the question of what is known about production. If a probe contradicts a prediction, keep both records, minimize the input, repeat with fresh controls, then revise the affected claim or narrow its scope. A missing request alone cannot establish refusal. Keep discovery probes separate from held-out predictions of combinations such as token × malformed key × line boundary. Publish unresolved disagreements alongside successes. Keep live probing outside package checks.

Follow the [crawler probe protocol](crawler-fetch-probes.md). Write the prediction, controls and interpretation criteria before exposure. Verify crawler identity, record which robots bytes were served, allow for caches and redirects and keep ambiguous observations unresolved. Split results by surface when the tester and crawler disagree. For a live crawler claim, a reproducible controlled live observation takes precedence over a contradictory prediction from the tester. Preserve the tester result in its own scope.

**Neither suite may use robotstxtr output as the authority for expected behavior.** Output may seed candidate verdicts or diagnostic tuples only if reviewers independently derive or verify each expectation against the stated rule and its evidence before acceptance. Reviewed snapshots of presentation, such as print output and diagnostic wording, may be recorded from actual output. A change to an expected value must identify the rule family, old and new expectations and the evidence or derivation that justifies the change. Review that reasoning independently of the implementation diff. Generate pages from reviewed expectations and label actual run results separately.

## First executable page

Start with [compliance case](../tests/spec/compliance.jsonl) `stacked-agents-crawl-delay-bingbot`. Use its original bytes, token bingbot, URL https://example.com/private and default URL reading. Each line ends in LF, including the last.

    User-agent: bingbot
    Crawl-delay: 10
    User-agent: *
    Disallow: /private

| Reader | Effective group token | With line 2 | Delete line 2 only |
|---|---|---|---|
| Bing | bingbot | Allow by default, no winning line | Disallow, line 3 |
| Google | bingbot | Disallow, line 4 | Disallow, line 3 |
| RFC 9309 | bingbot | Disallow, line 4 | Disallow, line 3 |

These are local replay results. The existing case cites Bing Webmaster tester observations for the first verdict. Check the control against independent evidence before promoting it. The Bing model ends the stacked agent run at Crawl-delay. The named group no longer shares the wildcard group's prohibition. The tester verdict alone cannot establish Microsoft's internal parse tree.

The second control requests `https://example.com/public`. All three readers allowed it by default with no winning line for both bodies in local replay. Assert the inventory where available. A deliberately broken adapter returning the right decision with the wrong line must fail. A second mutation that merges the Bing groups must fail. Keep the distinction between an externally supported outcome and a locally required explanation in the rendered table.

## A second case that constrains the design

Use the Bing reader with three consecutive agent lines and one access directive. Change only the directive spelling. Request `https://example.com/x` once for each token.

    User-agent: bingbot
    User-agent: adidxbot
    User-agent: OtherBot
    Disallow: /x

| Field name | bingbot | adidxbot | OtherBot |
|---|---|---|---|
| Disallow | Disallow | Disallow | Disallow |
| Disalow | Disallow | Disallow | Allow |
| Dissallow | Disallow | Disallow | Allow |

These are local replay results. A wildcard group would confound this experiment because adidxbot ignores it. The [native policy](../src/vendor/robotstxtbing/src/policy.cpp) can retain multiple readings of one body. A prepared document must preserve this ability. The mixed-token batch and its reverse agreed with single calls on all nine decisions in local replay. Keep both orderings as controls. A single cached Bingbot inventory reused for every token should fail the explanation tests.

## Portable reference

Evolve [tests/spec/](../tests/spec/README.md) in place. Keep existing IDs and vendor formats. A rule family owns a short statement, scope, exclusions, evidence references, teaching cases and links to bulk rows. Use UTF-8 literal bodies with explicit line endings for readable examples, hex for arbitrary bytes, deterministic generators for boundaries. Require exactly one representation. Render visible escapes and byte offsets. Never silently normalize line endings.

* Replay a supplied document or recorded fetch evidence. Keep network acquisition and its R transport tests separate.
* Prepare a URL. Record original spelling, recipe and revision, matcher URL, backend target bytes when exposed, and any fallback. Bind a named rurl operation only where robotstxtr actually uses it. Keep origin construction separate. Test encoded dots, empty queries, fragments and lower-case escapes across recipes.
* Inspect a document under a specified profile. Report input window, transformations, groups, rules and diagnostics where available. Label offsets by byte space. A replacement character can break the mapping to original bytes.
* Decide for a token and target. Report policy and matcher statuses separately, effective token, winning rule or explicit absence, reason and decision. Include an end-to-end operation to catch wiring errors.

### What the verifier scores

The specification defines each scope, its required fields and its case list before an adapter runs. A backend can evaluate a whole request in one pass. Its supported operations determine which complete scopes it can claim. They cannot shrink a scope.

- Every scored decision case requires an explicit expected outcome, including an explicit non-decision where warranted. The outcome-only scope needs no trace. Run the fast and full paths against the same decision cases and compare all retained fields.
- A trace scope additionally requires its named explanation fields. A parse-only case belongs to an inspection scope. An inconclusive probe remains in the evidence counts with no verdict. Report exclusions and unsupported scopes separately. An empty scope earns no pass.
- Reject any case with no assertions in its assigned scope. An omitted optional expectation asserts nothing. Explicit absence requires a returned field. Empty bytes, unavailable information, refusal, no match and no decision are distinct. A missing required field fails even if the adapter declares it unsupported.
- Send only inputs and opaque correlation IDs to a stdin/stdout adapter. Keep expected outputs and comparison in the verifier. Reject duplicate IDs, missing or extra responses and malformed wire encodings. Preserve arbitrary document bytes, including malformed UTF-8.

For the first page, invert a verdict, merge the Bing groups, return the correct verdict with a wrong winning line, omit that field, erase the outcome expectation and duplicate a case ID. The first two must fail decision checks. The next two must fail explanation checks while the verdict still passes. The last two must fail validation before execution. Require agreement between the portable verifier and testthat on these failures.

Generate the disagreement pages, profile coverage, examples and evidence links from reviewed assertions. Show expected behavior separately from versioned run results. Keep tutorials, design rationale and investigation methods authored. Do not copy private corpus inputs into examples. Derive a coverage matrix by joining the public profile list to the suites, with reasons for exclusions. For example, the current compliance schema names six readers while the package has seven including Gemini, which has separate AI evidence.

Keep the compact [vendor corpus index](../tests/spec/corpus-index.json) and [AI observations](../tests/spec/ai-readers/README.md) linked to their original formats. Give a small example a readable rationale. Bulk cases need only stable links to the claims they exercise. Version the data format independently of the R API. A portable verifier should run without R against a supplied adapter. Test the same cases from a clean R source archive without introducing a runtime dependency on development tools.

## Readers and independent parsers

A reader is a versioned named configuration for an R caller. Resolve shared choices once per compatible batch and preserve row-specific semantics. A plan selects the surface, token binding, fetch policy, body treatment, URL recipe, backend revision and evidence scope. Record overrides and distinguish a simulated token from a measured product. Preserve v1 behavior for explicit combinations. These choices describe the request and impose no common order of internal parser stages. For a newly probed product, start with a baseline and explicit evidenced differences. Test their interactions on held-out examples. Keep exceptional algorithms in named functions with tests. Avoid a growing table of parser switches.

Keep the three native implementations and the R RFC matcher. `R/matcher-batch-v1.R` already shares transport and exact body grouping. A common syntax tree that assumes a directive is recognized before we know the reader and token would lose information. Bing even has token-sensitive key recognition. Share raw inputs and a vocabulary for reporting outcomes. Let each backend own scanning through winner selection. A new surface using existing semantics needs a profile. Require a minimized disagreement and evidence that an existing backend cannot express it cleanly before adding a parser. A future consolidation must pass differential tests of intermediate behavior, malformed inputs, limits, diagnostics and costs, and demonstrate a maintenance saving.

Use `R/parse-inventory-v1.R` as an observation interface. Its Bing view currently describes Bingbot. Key the view by the effective semantics, or mark other views unavailable. Keep RFC inventory unavailable until exposed by its own matcher. Where possible attach a winning rule ID from the deciding parse, scoped to document and view. A line number is useful for display but may not identify a rule across transformations. Keep optional explanations consistent with the decision path. Avoid parsing again with an approximate parser to explain a result.

Separate R/engine-contract-v1.R into profile definitions and resolution, evidence policy, batch execution, and public result projection. Move one function family at a time. In R/robots_validate.R first classify checks as byte facts, reader interpretations, cross-reader differences or advice. Take Bing's and Yandex's line kinds from their parsers' inventories (bing_inventory_kinds(), yandex_agent_lines()). Retain checks of ignored or damaged lines from original bytes. Give each diagnostic family a short file with stable codes, required facts, trigger cases and near misses. Format messages at the edge. Compare documents and validate from the same facts.

Preserve the [reader and token contract](reader-token-model.md), [separation of acquisition safety and policy](adr/0001-safety-level-vs-engine-ruleset.md) and [URL preprocessing rules](adr/0002-evaluator-url-preprocessing.md). A local refusal supplies no crawler verdict. Keep engine-specific explanations intact when projecting comparable fields for display.

## R costs and experiments

Local exploratory run with R 4.6.2, pkgload using the existing compiled library. The four-line Crawl-delay example, bingbot, 10,000 distinct URLs on example.com alternating /private and /public with numeric suffixes from 1 to 10,000. Median of five warm elapsed measurements. Rprof sampled three further full calls per reader at 2 ms.

| Reader | Default text API | Matcher adapter alone | Inclusive profile share of url_disagreement_v1 |
|---|---:|---:|---:|
| Bing | 3,866 ms | 256 ms | 64.9% |
| Google | 3,565 ms | 92 ms | 67.5% |

Decision, reason and winning line agreed on these inputs. The adapter does less work. This comparison cannot predict a speedup. About 51–52% of full samples were inside rurl::serialize_url, included in the comparison share. rurl_each_v1 already batches distinct inputs. This workload selects for unique URLs. Recheck installed builds, repeated URLs, one URL per body, mixed readers, small calls, many rules, long wildcards, invalid inputs, limits and complete validation. Measure allocations, peak memory, parse counts and throughput. Keep timings outside correctness tests.

1. Prototype a decision-only projection internally. Preserve the primary URL recipe, policy, refusals and warnings. Omit alternate-client comparisons and unused reporting work. Keep full v1 results unchanged. Never encode a skipped comparison as agreement. Compare every retained field to the full projection. Consider a public API only after measuring the gain.
2. On the full path, reuse URL preparation across compatible readers and documents within a call. Key it by original input semantics, recipe and revision. Keep backend target extraction separate. Reuse policy resolution per evidence row, ruleset, backend and reader, leaving token-dependent notes and warning aggregation intact. Measure single-source and all-distinct cases separately.
3. Investigate sharing Google's line collection and the match parse if profiles justify it. Consider persistent compiled documents only if repeated calls on the same body dominate real workloads. Avoid global caches and public external pointers by default.

## Working loop for maintainers and agents

Proposed local commands, each with a single responsibility.

    Rscript tools/spec.R explain stacked-agents-crawl-delay-bingbot
    Rscript tools/spec.R test --family group-boundaries
    Rscript tools/spec.R render --check

Explain should print a minimal R call, bytes with line numbers, the first observable difference, the evidence supporting that field and the owning module. If a stage is opaque, say so. Failures should include a replay command. Generate the index from the same data. Keep temporary observations under tmp/. A new claim starts with evidence, a positive case and a discriminating control. Run the focused suite, prove it detects a wrong implementation, then run the repository gate for a code change. Keep R-specific tests for recycling, encoding marks, missingness, conditions, result shape, ordering, transport, and equality of batch and scalar paths.

## Delivery and acceptance

Two starting points can proceed independently. These are candidate outcomes for later issue planning. Each issue should carry its own inputs, expected result, exclusions and verification instructions.

| Outcome | Evidence of completion |
|---|---|
| First reference page | Replay the Crawl-delay example and both controls offline, render the comparison from assertions and show which tests catch each deliberate error. |
| R baseline | A repeatable installed-package benchmark records workload, versions, elapsed time, memory and correctness. Explain the cost of alternate URL comparisons separately. |
| Reference expansion | After the page, exercise the three-token case and a partially evidenced live product. Show that an unknown stays unknown and a changed explanation cannot rewrite a measured verdict. |
| Faster decisions | After the baseline, demonstrate a measured benefit with projection parity on representative and adversarial inputs. Preserve full v1 results. |
| Shared facts | Once the relevant explanation tests exist, migrate one validator family and the corresponding comparison logic. Prove that ignored lines, token differences and diagnostic coverage survive. |

Keep API names, permanent document handles and parser consolidation open until experiments justify a decision. Retire duplicated prose or assertions only after demonstrating equivalent error detection. Preserve historical audits as dated evidence.
