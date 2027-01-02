#include "winner.h"

#include <cstddef>
#include <optional>
#include <string_view>
#include <vector>

#include "candidate_rules.h"
#include "matcher.h"
#include "robotstxtbing/result.h"

namespace robotstxtbing::detail {

namespace {

// The rule and the pattern of one candidate: compiled here, or before.
const MatchableRule& rule_of(const MatchableRule& rule) noexcept {
  return rule;
}
const MatchableRule& rule_of(const CompiledRule& compiled) noexcept {
  return compiled.rule;
}
CompiledPattern pattern_of(const MatchableRule& rule) {
  return compile_pattern(rule.value);
}
const CompiledPattern& pattern_of(const CompiledRule& compiled) noexcept {
  return compiled.pattern;
}

template <typename Candidate>
WinnerOutcome decide(const std::vector<Candidate>& candidates,
                     std::string_view target, WorkBudget& budget) {
  // Best matching rule so far, if any. The winner is the maximum matching value
  // byte length; at that length an Allow beats a Disallow; among equal
  // (length, type) rules the FIRST in document order wins attribution.
  const MatchableRule* winner = nullptr;
  std::size_t winner_length = 0;

  for (const Candidate& candidate : candidates) {
    const MatchableRule& rule = rule_of(candidate);
    const CompiledPattern& pattern = pattern_of(candidate);
    const MatchOutcome outcome = match_pattern(
        pattern, target, budget, rule.directory_bytes);
    if (outcome.status == MatchStatus::work_limit_exceeded) {
      return WinnerOutcome{WinnerStatus::work_limit_exceeded, Decision{}};
    }
    // Specificity key is the raw value byte length (see winner.h). A line's own
    // value is longer than its second one, so that one counts only alone.
    std::size_t length = rule.value.size();
    if (!outcome.matched) {
      if (!outcome.directory_matched) {
        continue;
      }
      length = rule.directory_bytes + 1;
    }

    // Equal length: Allow beats Disallow (tie-allow-wins). If both are the same
    // type, keep the first in document order (stable attribution ->
    // duplicate-inert). Only a later Allow can displace a current Disallow.
    if (winner == nullptr || length > winner_length ||
        (length == winner_length && rule.type == RuleType::allow &&
         winner->type == RuleType::disallow)) {
      winner = &rule;
      winner_length = length;
    }
  }

  Decision decision;
  if (winner == nullptr) {
    decision.access = AccessDecision::allow;
    decision.source = DecisionSource::default_allow;
    decision.matched_rule = std::nullopt;
  } else {
    decision.access = winner->type == RuleType::allow ? AccessDecision::allow
                                                      : AccessDecision::disallow;
    decision.source = DecisionSource::rule;
    decision.matched_rule =
        make_rule_match(winner->type, winner->value, winner->line);
  }
  return WinnerOutcome{WinnerStatus::ok, decision};
}

}  // namespace

WinnerOutcome decide_winner(const std::vector<MatchableRule>& rules,
                            std::string_view target, WorkBudget& budget) {
  return decide(rules, target, budget);
}

std::vector<CompiledRule> compile_rules(
    const std::vector<MatchableRule>& rules) {
  std::vector<CompiledRule> compiled;
  compiled.reserve(rules.size());
  for (const MatchableRule& rule : rules) {
    compiled.push_back(CompiledRule{rule, compile_pattern(rule.value)});
    compiled.back().pattern.primitives.shrink_to_fit();
  }
  return compiled;
}

WinnerOutcome decide_winner(const std::vector<CompiledRule>& rules,
                            std::string_view target, WorkBudget& budget) {
  return decide(rules, target, budget);
}

}  // namespace robotstxtbing::detail
