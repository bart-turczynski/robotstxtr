#ifndef ROBOTSTXTYANDEX_RESULT_H_
#define ROBOTSTXTYANDEX_RESULT_H_

#include <cstddef>
#include <optional>
#include <string>
#include <vector>

namespace robotstxtyandex {

enum class DecisionSource {
  rule_allow,
  rule_disallow,
  // Yandex gives an original empty Disallow the access effect of Allow: /.
  // matched_rule retains the original disallow type, empty value, and line.
  effective_empty_disallow,
  default_allow,
};

enum class RuleType {
  allow,
  disallow,
};

struct RuleMatch {
  std::size_t line;
  RuleType type;
  std::string value;
};

struct MatchResult {
  bool allowed;
  DecisionSource source;
  std::optional<RuleMatch> matched_rule;
};

enum class EvaluationStatus {
  evaluated,
  invalid_request_target,
  unsupported_crawler,
};

struct CheckedEvaluationResult {
  EvaluationStatus status;
  std::optional<MatchResult> match;
};

// The generic token mode (YDX-vmsxfcsc, maintainer decision A of
// 2026-11-28). `Policy::EvaluateToken` reports which selection profile decided
// a product token, which tier of groups applied, and the groups themselves.
// None of these types is part of `CheckedEvaluationResult`, which is
// unchanged. See docs/API.md, "Token evaluation".

// The rule that selected the groups. The two recorded profiles keep their
// tester-observed selection; `generic_token` is project behavior: the token's
// own groups, else the `*` groups, else none.
enum class SelectionProfile {
  yandex_profile,
  yandex_additional_bot_profile,
  generic_token,
};

// `named`: groups naming the token decided. `wildcard`: no group names the
// token and the `*` groups decided. `none`: no group applies, so the result
// is `default_allow`.
enum class SelectionTier {
  named,
  wildcard,
  none,
};

struct SelectedGroup {
  // 1-based line of the group's first `User-agent` field.
  std::size_t start_line;
  // 1-based lines of every `User-agent` field of the group that qualified it
  // at the selected tier, in physical order.
  std::vector<std::size_t> qualifying_user_agent_lines;
};

struct TokenSelection {
  SelectionProfile profile;
  SelectionTier tier;
  // Every group at the selected tier, in physical order: repeated groups that
  // merge are each listed, and a group with zero rules is kept.
  std::vector<SelectedGroup> groups;
};

struct TokenEvaluationResult {
  EvaluationStatus status;
  std::optional<MatchResult> match;
  // Present exactly when `status` is `evaluated`.
  std::optional<TokenSelection> selection;
};

}  // namespace robotstxtyandex

#endif  // ROBOTSTXTYANDEX_RESULT_H_
