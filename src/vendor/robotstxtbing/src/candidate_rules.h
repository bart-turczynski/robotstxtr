#ifndef ROBOTSTXTBING_SRC_CANDIDATE_RULES_H_
#define ROBOTSTXTBING_SRC_CANDIDATE_RULES_H_

#include <cstddef>
#include <string_view>
#include <vector>

#include "access_grouping.h"
#include "robotstxtbing/result.h"

namespace robotstxtbing::detail {

// §17 inert-record wiring (BING-wppwptlr, IMPL U5).
//
// This unit builds the MATCHABLE CANDIDATE RULE LIST that the winner (U4) and
// Policy::Evaluate (U6) run against a request-target. It consumes the record
// indices U1 selection returned (grouped, non-orphan allow/disallow records in
// document order) and DROPS the records that are INERT before any matching can
// happen. Dropping here — rather than at match time — guarantees an inert record
// can neither block a target nor override a real rule beside it.
//
// The filtering rule this unit adds is: an access record is inert and
// contributes NO candidate rule when its VALUE is
//   * EMPTY, which reproduces the accepted empty-disallow-inert /
//     empty-allow-inert cells
//     (corpus/observations/{bingbot,adidxbot}-empty-access-v1); or
//   * contains, anywhere, the UTF-8 encoding of a member of the measured inert
//     set: U+0081, U+008D, U+008F, U+0090, U+009D; U+00A0-U+00FF; U+0301,
//     U+0304, U+0305, U+0308, U+030A, U+0327 (spec §10 amendment of 2026-12-03,
//     owner ruling, BING-yhfmjkuj); U+0110, U+2019, U+20AC (amendment of
//     2026-12-26, owner ruling); evidence labels in docs/DECISIONS.md.
// Byte-transparent: inertness is decided on the raw value bytes, by byte
// sequences (C2 xx, C3 xx, C4 90, CC xx, E2 80 99, E2 82 AC), never by decoding
// or normalization. Malformed UTF-8 is ordinary bytes; every other non-ASCII
// byte, U+0080 included, matches as is.
// Allow and Disallow values alike, in every profile and the generic token mode.
// Unlike an empty value (which the parser reports as empty_access_rule), a
// dropped member rule emits NO diagnostic: the Tester reports 0 errors and 0
// warnings for these rules. Like an empty value, the dropped record was still
// grouped upstream, so it ends a stacked User-agent run and keeps its group
// selected (inferred from empty-value semantics).
//
// The other three accepted §17 cells in this unit's scope are ALREADY handled
// upstream and are NOT re-decided here:
//   * orphan-rule-discarded — U1 selection never selects an orphan access record
//     (an access record before the first User-agent belongs to no group), so it
//     never reaches this builder;
//   * missing-leading-slash — a value with no leading slash is NOT inert: it is a
//     genuine matchable rule that the U3 matcher matches LITERALLY (so it does not
//     prefix a rooted `/...` target). It is emitted like any canonical rule;
//   * field-name-case / optional-whitespace / inline-comment — classified by the
//     directive lexer before grouping; the values reaching here are already
//     recognized and trimmed.

// One matchable candidate rule: the type, the verbatim value bytes (a view into
// the owning AccessGroupingIr's record value), and the 1-based physical source
// line. U4 consumes a vector of these in document order.
//
// `directory_bytes` is 0 for a line read as written only. For an index Allow (spec
// §10 amendment of 2026-12-31) it is the length of the directory the line opens too:
// the line has a second value, the first `directory_bytes` bytes of `value` and then
// a terminal `$`.
struct MatchableRule {
  RuleType type;
  std::string_view value;
  std::size_t line;
  std::size_t directory_bytes = 0;
};

// Whether an index Allow, one whose value has `/index.htm` at its last slash, also
// opens the directory itself: `Allow: /d/index.html` counts as `Allow: /d/$` too.
// Bingbot and AdIdxBot: yes. The generic token mode: no.
enum class IndexAllow { as_written, opens_directory };

// Whether a selected access record is INERT (contributes no candidate rule).
// True iff its value bytes are empty (AccessValueStatus::empty) or contain the
// UTF-8 encoding of a member of the measured inert set (see above). A
// missing-leading-slash or canonical value is NOT inert.
bool is_inert_access_record(const ClassifiedRecord& record) noexcept;

// Build the ordered matchable candidate rule list for a profile from the U1
// selection. For each selected record index (already grouped/non-orphan and an
// allow/disallow access record), skip it if inert; otherwise emit
// a MatchableRule carrying its RuleType, verbatim value view, and source line, in
// document order. With `opens_directory`, an index Allow gets its directory_bytes.
std::vector<MatchableRule> build_matchable_rules(
    const AccessGroupingIr& ir,
    const std::vector<std::size_t>& selected_record_indices,
    IndexAllow index_allow);

}  // namespace robotstxtbing::detail

#endif  // ROBOTSTXTBING_SRC_CANDIDATE_RULES_H_
