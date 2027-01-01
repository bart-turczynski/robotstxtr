#ifndef ROBOTSTXTBING_SRC_MATCHER_H_
#define ROBOTSTXTBING_SRC_MATCHER_H_

#include <cstddef>
#include <cstdint>
#include <string>
#include <string_view>
#include <vector>

#include "robotstxtbing/result.h"

namespace robotstxtbing::detail {

// Byte-oriented, NONRECURSIVE matcher core for Bing access-rule values.
//
// An ordinary plain value matches a request-target when the value is a byte-wise
// PREFIX of the target (BING-mcwoupdm, IMPL U2); `*`, a terminal `$` and `%HH`
// have the §10 effects given at `compile_pattern` (BING-lkzrahxu, IMPL U3). One
// compiler and one matcher serve both. NO URL parsing, NO Unicode, NO
// percent-decoding, NO backtracking, NO recursion.

// Kind of a compiled-pattern primitive: `literal` bytes, a `wildcard` (a `*`,
// absorbing any byte run including the empty run and `/`), or an `end_anchor` (a
// terminal `$`, requiring the target to be fully consumed).
enum class PatternPrimitiveKind {
  literal,
  wildcard,
  end_anchor,
};

// A single primitive of a compiled pattern. A `literal` is `length` bytes of the
// pattern's `literals` from `offset`; both are 0 for the other kinds. 12 bytes,
// because a TokenEvaluator keeps the patterns of all its rules and a value can
// hold a primitive per byte. Offsets fit: a value is no longer than a physical
// line (limits.h).
struct PatternPrimitive {
  PatternPrimitiveKind kind;
  std::uint32_t offset;
  std::uint32_t length;
};

// A compiled representation of one access-rule value: its primitives in source
// order. A nonempty ordinary plain value is exactly one `literal` primitive
// carrying the whole value; an empty value has no primitives.
struct CompiledPattern {
  std::string literals;  // the bytes of all literal primitives, in source order
  std::vector<PatternPrimitive> primitives;

  std::string_view bytes(const PatternPrimitive& primitive) const noexcept {
    return {literals.data() + primitive.offset, primitive.length};
  }
};

// Compile a rule value that MAY carry the §10 special primitives into a
// CompiledPattern (BING-lkzrahxu, IMPL U3). Byte-oriented, no URL/Unicode/
// percent-decode/normalization. Recognizes exactly four metacharacter effects,
// all as tester_observed:
//   * `*`  -> a `wildcard` primitive (absorbs any run, incl. empty and `/`);
//   * a `$` that is the LAST byte of the value -> a terminal `end_anchor`;
//     a `$` anywhere else is a literal byte (neither wildcard nor anchor);
//   * a `%` immediately followed by two ASCII hex digits -> the `%` plus those
//     two digits UPPER-CASED into the literal (the pattern-hex-case-indifferent
//     rule: an upper-cased pattern triplet compared byte-wise to the verbatim
//     target reproduces both hex-case cells); a triplet is NEVER decoded, and a
//     `%` NOT followed by two hex digits stays a literal `%`;
//   * every other byte (including `?`, `#`, a non-terminal `$`, a percent-
//     encoded `*` such as `%2A`) is a verbatim literal byte.
// `#`-comment stripping and OWS-trim are already performed by the lexer on the
// value this receives, so no `#` handling lives here. Consecutive literal bytes
// are merged into one `literal` primitive in source order.
CompiledPattern compile_pattern(std::string_view value);

// Outcome of a single match attempt.
enum class MatchStatus {
  // The match ran to completion within budget; `matched` is meaningful.
  ok,
  // The work budget was exhausted mid-match; `matched` is NOT meaningful and the
  // caller must surface EvaluationStatus::work_limit_exceeded.
  work_limit_exceeded,
};

struct MatchOutcome {
  MatchStatus status;
  bool matched;
  // Whether the pattern's directory matched (see match_pattern).
  bool directory_matched = false;
};

// A monotone work-unit budget shared across all match attempts of one
// evaluation. One unit is charged per byte comparison the matcher performs, so
// the total effort of matching every rule against a target is bounded by the
// budget the caller seeds (see kMaxMatcherWorkUnits in limits.h).
class WorkBudget {
 public:
  explicit WorkBudget(std::size_t max_units) noexcept : remaining_(max_units) {}

  // Charge `units` of work. Returns true if the budget absorbed the charge;
  // returns false and latches `exceeded()` when the charge would overrun. Once
  // exceeded, the budget stays exceeded (monotone) and `remaining()` is 0.
  bool spend(std::size_t units) noexcept {
    if (exceeded_ || units > remaining_) {
      remaining_ = 0;
      exceeded_ = true;
      return false;
    }
    remaining_ -= units;
    return true;
  }

  bool exceeded() const noexcept { return exceeded_; }
  std::size_t remaining() const noexcept { return remaining_; }

 private:
  std::size_t remaining_;
  bool exceeded_ = false;
};

// The match (U3). START-ANCHORED: the pattern must align from target byte 0.
// Literal segments are separated by `*` wildcards; the first segment (before any
// `*`) must match at position 0, and each later segment matches at its LEFTMOST occurrence at or
// after the current position (greedy, NONRECURSIVE, NO backtracking — a `*`
// absorbs the run between segments). A terminal `end_anchor` requires the whole
// target to be consumed: a `*$` tail matches to end (the `*` absorbs the rest),
// and an anchored final literal segment must land exactly at the target end
// (matched as a suffix, not leftmost). With no terminal anchor the semantics are
// PREFIX: a pure-literal pattern matches when its bytes start the target. One
// work unit is charged per byte comparison, so a pathological pattern exhausts
// the budget (returning `work_limit_exceeded`) instead of hanging. A literal
// longer than what is left of the target is no match and charges nothing.
//
// `directory_bytes`, unless 0, is the length of the start of the value the pattern
// was compiled from, up to and including a slash (spec §10 amendment of
// 2026-12-31). `directory_matched` then tells whether that start and a terminal `$`
// match the target. It is meaningful iff the status is `ok` and `matched` is false.
// It takes one more comparison, of the literal bytes up to that slash with as many
// of the target. That is not charged, so the outcome of the pattern itself is the
// same with and without `directory_bytes`.
MatchOutcome match_pattern(const CompiledPattern& pattern,
                           std::string_view target, WorkBudget& budget,
                           std::size_t directory_bytes = 0) noexcept;

// RuleMatch population scaffolding, consumable by the winner/Evaluate units
// (U4/U6). Builds the public RuleMatch describing which rule was matched. `value`
// bytes are copied verbatim (byte-transparent).
RuleMatch make_rule_match(RuleType type, std::string_view value,
                          std::size_t line);

}  // namespace robotstxtbing::detail

#endif  // ROBOTSTXTBING_SRC_MATCHER_H_
