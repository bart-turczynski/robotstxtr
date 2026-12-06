#include "policy_engine.h"

#include <optional>
#include <string_view>
#include <utility>
#include <vector>

#include "access_matcher.h"
#include "crawler_selector.h"

namespace robotstxtyandex::detail {
namespace {

// Only the UNENCODED delimiter is the violation: the contract excludes the
// fragment and the evaluator does not strip one, so a target carrying '#'
// cannot be answered over its raw bytes. A percent-encoded `%23` is an
// ordinary path byte and stays in contract on every code path.
bool IsInContractRequestTarget(std::string_view request_target) noexcept {
  return !request_target.empty() && request_target.front() == '/' &&
         request_target.find('#') == std::string_view::npos;
}

}  // namespace

MatchResult EvaluateAccess(const ParserIr& ir, std::string_view crawler,
                           std::string_view request_target) {
  CheckedEvaluationResult checked =
      EvaluateAccessChecked(ir, crawler, request_target);
  if (!checked.match.has_value()) {
    return {true, DecisionSource::default_allow, std::nullopt};
  }
  return std::move(*checked.match);
}

CheckedEvaluationResult EvaluateAccessChecked(
    const ParserIr& ir, std::string_view crawler,
    std::string_view request_target) {
  const std::optional<CrawlerProfile> profile = ParseCrawlerProfile(crawler);
  if (!profile.has_value()) {
    return {EvaluationStatus::unsupported_crawler, std::nullopt};
  }
  if (!IsInContractRequestTarget(request_target)) {
    return {EvaluationStatus::invalid_request_target, std::nullopt};
  }

  const std::vector<AccessRuleView> rules =
      SelectAccessRules(ir.groups(), *profile);
  return {EvaluationStatus::evaluated,
          MatchAccessRules(rules, request_target)};
}

TokenEvaluationResult EvaluateAccessToken(const ParserIr& ir,
                                          std::string_view product_token,
                                          std::string_view request_target) {
  // A recorded profile name keeps its profile; it never reaches the generic
  // path. Every recorded name is an identifier, so the grammar screen refuses
  // nothing the profiles accept.
  const std::optional<CrawlerProfile> profile =
      ParseCrawlerProfile(product_token);
  // The generic mode: the token's own groups, else `*`, else none.
  ProfileSelector selector = GenericSelector(product_token);
  if (profile.has_value()) {
    selector = SelectorFor(*profile);
  } else if (!IsProductTokenIdentifier(product_token)) {
    return {EvaluationStatus::unsupported_crawler, std::nullopt, std::nullopt};
  }
  if (!IsInContractRequestTarget(request_target)) {
    return {EvaluationStatus::invalid_request_target, std::nullopt,
            std::nullopt};
  }

  TokenRuleSelection selection = SelectTokenAccessRules(ir.groups(), selector);
  MatchResult match = MatchAccessRules(selection.rules, request_target);
  return {EvaluationStatus::evaluated, std::move(match),
          TokenSelection{selector.profile, selection.tier,
                         std::move(selection.groups)}};
}

}  // namespace robotstxtyandex::detail
