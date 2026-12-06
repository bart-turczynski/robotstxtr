#ifndef ROBOTSTXTYANDEX_SRC_ACCESS_MATCHER_H_
#define ROBOTSTXTYANDEX_SRC_ACCESS_MATCHER_H_

#include <cstddef>
#include <optional>
#include <string>
#include <string_view>
#include <vector>

#include "robotstxtyandex/result.h"

namespace robotstxtyandex::detail {

struct AccessRuleView {
  std::size_t line;
  RuleType type;
  std::string_view value;
};

// Matches one nonempty access-rule value against request-target bytes. A
// terminal '$' anchors the expression; otherwise a trailing '*' is implicit.
// Empty directive semantics are handled by rule selection, not this predicate.
// Runtime is linear in the combined pattern and request-target sizes.
bool AccessPatternMatches(std::string_view pattern,
                          std::string_view request_target);

// Returns the evidence-backed 0.1.0 specificity: the number of literal
// pattern bytes after excluding every '*' and a terminal '$'. Empty Disallow
// is assigned effective-root specificity by MatchAccessRules, not here.
std::size_t AccessRuleSpecificity(std::string_view pattern) noexcept;

// Returns the request target as Yandex compares it with access rules (Y4, Y7):
// a well-formed escape of an RFC 3986 unreserved character is decoded, every
// other well-formed `%HH` escape gets upper-case hex digits, and each byte
// >= 0x80 becomes an upper-case `%HH` escape. A malformed escape (`%G1`, a
// trailing `%` or `%H`) and every other byte are kept as written, except that
// a kept `%` becomes `%25` when the two result bytes after it are hex digits,
// so no decoded byte completes an escape (`/%%37E` is `/%257E`, not `/%7E`)
// and the function is idempotent. Rules are never normalized. Linear in the
// target size.
std::string NormalizeRequestTarget(std::string_view request_target);

// Why a rule can never match a normalized request target.
enum class UnmatchableReason {
  raw_non_ascii,      // a raw byte >= 0x80
  unreserved_escape,  // a well-formed escape of an unreserved character
  lower_case_escape,  // another well-formed escape with a lower-case digit
};

struct UnmatchableRuleByte {
  std::size_t offset;  // Zero-based offset of the byte or the escape's `%`.
  UnmatchableReason reason;
};

// Returns the first byte of `pattern` that no normalized request target can
// contain, scanning escapes as NormalizeRequestTarget does, or nothing when
// every byte can occur. Such a rule matches no target. Linear.
std::optional<UnmatchableRuleByte> FindUnmatchableRuleByte(
    std::string_view pattern) noexcept;

// Matches all supported access patterns against the normalized request
// target and returns the semantic winner, reporting the rule as written.
// Equal specificity prefers Allow; otherwise identical winners report the
// earliest physical line as deterministic project behavior.
MatchResult MatchAccessRules(const std::vector<AccessRuleView>& rules,
                             std::string_view request_target);

}  // namespace robotstxtyandex::detail

#endif  // ROBOTSTXTYANDEX_SRC_ACCESS_MATCHER_H_
