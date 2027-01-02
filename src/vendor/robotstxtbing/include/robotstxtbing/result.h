#ifndef ROBOTSTXTBING_RESULT_H_
#define ROBOTSTXTBING_RESULT_H_

#include <cstddef>
#include <optional>
#include <string>
#include <vector>

#include "robotstxtbing/diagnostic.h"
#include "robotstxtbing/policy.h"

namespace robotstxtbing {

enum class ParseStatus {
  parsed,
  body_limit_exceeded,
  line_length_limit_exceeded,
  record_limit_exceeded,
  rule_limit_exceeded,
};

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

// The line that decided, its value as written. An `Allow` for an index page also
// opens its directory (spec 10, amendment of 2026-12-31): for `/d/` the value here
// can be `/d/index.html`, which does not match `/d/` when read as a pattern.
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

// The generic token mode (BING-qbleilcu; maintainer decision A, 2026-11-28).
// Policy::EvaluateToken reports, beside the decision, which selection profile
// and tier decided and which groups it used. The library reports no provenance
// label: docs/CLAIMS.md maps `generic_token` to project_behavior /
// exact_else_wildcard, and each recorded profile to its tester_observed grade
// and frozen mode. For both recorded profiles that mode includes the name, then
// a dot or an ASCII digit, then anything (`bingbot2`, `adidxbot.x`; spec §8
// amendment of 2026-12-26). For bingbot_profile it also includes the B2 suffix
// boundary (spec §8 amendment of 2026-12-05): a value of `bingbot` then `/`,
// SP or `*` names the token too. The observed spellings are tester_observed;
// the generalizations (other digits, any bytes after the boundary byte, a bare
// boundary byte, the case fold) are inferred.

// Which selection algorithm the token resolved to.
enum class SelectionProfile {
  bingbot_profile,   // the Bingbot table (exact_else_wildcard + boundaries)
  adidxbot_profile,  // the AdIdxBot table (exact_only + dot-or-digit boundary)
  generic_token,     // any other RFC 9309 product token (exact_else_wildcard)
};

// Whose groups decided: the groups naming the token (`named`), the `*` group(s)
// (`wildcard`), or none (nothing applies, so the default allow decides).
enum class SelectionTier { named, wildcard, none };

// One group the selection used. `start_line` is the 1-based line of the group's
// first User-agent line; `qualifying_user_agent_lines` are the 1-based lines of
// every User-agent line that qualified the group at the deciding tier (those
// naming the token for `named`, a suffixed line included; `*` for
// `wildcard`), in physical order.
struct SelectedGroup {
  std::size_t start_line;
  std::vector<std::size_t> qualifying_user_agent_lines;
};

// `groups` lists every group used, in physical order, including merged groups
// and groups with zero rules. It is empty iff `tier` is `none`.
struct TokenSelection {
  SelectionProfile profile;
  SelectionTier tier;
  std::vector<SelectedGroup> groups;
};

// `status` and `decision` are exactly what Policy::Evaluate gives for a
// recorded token, with the same shapes (spec 6.3). `selection` is present iff
// `status` is `evaluated`.
struct TokenEvaluationResult {
  EvaluationStatus status;
  std::optional<Decision> decision;
  std::optional<TokenSelection> selection;
};

struct ParseResult {
  ParseStatus status;
  std::optional<Policy> policy;
  std::vector<Diagnostic> diagnostics;
};

}  // namespace robotstxtbing

#endif  // ROBOTSTXTBING_RESULT_H_
