#include "robotstxtyandex/policy.h"

#include <memory>
#include <optional>
#include <string_view>
#include <utility>
#include <vector>

#include "access_matcher.h"
#include "crawler_selector.h"
#include "directive_lexer.h"
#include "parser_ir.h"
#include "physical_line_scanner.h"

namespace robotstxtyandex {
namespace {

// Only the UNENCODED delimiter is the violation: the contract excludes the
// fragment and the evaluator does not strip one, so a target carrying '#'
// cannot be answered over its raw bytes. A percent-encoded `%23` is an
// ordinary path byte and stays in contract on every code path.
bool IsInContractRequestTarget(std::string_view request_target) noexcept {
  return !request_target.empty() && request_target.front() == '/' &&
         request_target.find('#') == std::string_view::npos;
}

// One evaluation, in either mode. The target is checked between the two
// selection steps: an unsupported crawler takes precedence over an invalid
// target, and an invalid target doesn't need the selection.
TokenEvaluationResult EvaluateInMode(const detail::ParserIr& ir,
                                     std::string_view crawler,
                                     detail::TokenMode mode,
                                     std::string_view request_target) {
  const std::optional<detail::RecognizedToken> token =
      detail::RecognizeToken(crawler, mode);
  if (!token.has_value()) {
    return {EvaluationStatus::unsupported_crawler, std::nullopt, std::nullopt};
  }
  if (!IsInContractRequestTarget(request_target)) {
    return {EvaluationStatus::invalid_request_target, std::nullopt,
            std::nullopt};
  }

  detail::SelectedRules selected = detail::SelectRules(ir.groups(), *token);
  MatchResult match = detail::MatchAccessRules(selected.rules, request_target);
  return {EvaluationStatus::evaluated, std::move(match),
          std::move(selected.selection)};
}

// What one product token selects: everything EvaluateToken needs besides the
// target. `selection` is absent, and `rules` empty, for a token outside the
// identifier grammar. The rule views remain valid while the IR is alive.
struct TokenRules {
  std::optional<TokenSelection> selection;
  std::vector<detail::AccessRuleView> rules;
};

TokenRules SelectTokenRules(const detail::ParserIr& ir,
                            std::string_view product_token) {
  const std::optional<detail::RecognizedToken> token = detail::RecognizeToken(
      product_token, detail::TokenMode::any_identifier);
  if (!token.has_value()) {
    return {std::nullopt, {}};
  }
  detail::SelectedRules selected = detail::SelectRules(ir.groups(), *token);
  return {std::move(selected.selection), std::move(selected.rules)};
}

}  // namespace

struct Policy::Impl {
  Impl(detail::ParserIr parser_ir_value, ParsedPolicy parsed_value)
      : parser_ir(std::move(parser_ir_value)), parsed(std::move(parsed_value)) {}

  const detail::ParserIr parser_ir;
  const ParsedPolicy parsed;
};

Policy::Policy(std::shared_ptr<const Impl> impl) noexcept
    : impl_(std::move(impl)) {}

Policy::Policy(const Policy&) noexcept = default;
Policy::Policy(Policy&&) noexcept = default;
Policy& Policy::operator=(const Policy&) noexcept = default;
Policy& Policy::operator=(Policy&&) noexcept = default;
Policy::~Policy() = default;

ParseResult Policy::Parse(std::string_view body) {
  // The scan and its copy of the body end with this statement: the lexer owns
  // everything that the parser reads.
  const detail::DirectiveLex lex{detail::PhysicalLineScan(body)};
  ParsedPolicy inventory;
  detail::ParserIr parser_ir(lex, &inventory);
  inventory.diagnostics = parser_ir.diagnostics();
  std::vector<Diagnostic> diagnostics = parser_ir.diagnostics();
  return {Policy(std::make_shared<Impl>(std::move(parser_ir),
                                        std::move(inventory))),
          std::move(diagnostics)};
}

MatchResult Policy::Evaluate(std::string_view crawler,
                             std::string_view request_target) const {
  CheckedEvaluationResult checked = EvaluateChecked(crawler, request_target);
  if (!checked.match.has_value()) {
    return {true, DecisionSource::default_allow, std::nullopt};
  }
  return std::move(*checked.match);
}

CheckedEvaluationResult Policy::EvaluateChecked(
    std::string_view crawler, std::string_view request_target) const {
  TokenEvaluationResult result =
      EvaluateInMode(impl_->parser_ir, crawler,
                     detail::TokenMode::recorded_profiles, request_target);
  return {result.status, std::move(result.match)};
}

TokenEvaluationResult Policy::EvaluateToken(
    std::string_view product_token, std::string_view request_target) const {
  return EvaluateInMode(impl_->parser_ir, product_token,
                        detail::TokenMode::any_identifier, request_target);
}

struct TokenMatcher::Impl {
  Impl(const Policy& policy_value, TokenRules token_value)
      : policy(policy_value), token(std::move(token_value)) {}

  const Policy policy;  // Keeps the rules that `token` views alive.
  const TokenRules token;
};

TokenMatcher::TokenMatcher(std::shared_ptr<const Impl> impl) noexcept
    : impl_(std::move(impl)) {}

TokenMatcher::TokenMatcher(const TokenMatcher&) noexcept = default;
TokenMatcher::TokenMatcher(TokenMatcher&&) noexcept = default;
TokenMatcher& TokenMatcher::operator=(const TokenMatcher&) noexcept = default;
TokenMatcher& TokenMatcher::operator=(TokenMatcher&&) noexcept = default;
TokenMatcher::~TokenMatcher() = default;

TokenMatcher Policy::MatcherFor(std::string_view product_token) const {
  return TokenMatcher(std::make_shared<TokenMatcher::Impl>(
      *this, SelectTokenRules(impl_->parser_ir, product_token)));
}

CheckedEvaluationResult TokenMatcher::Evaluate(
    std::string_view request_target) const {
  if (!impl_->token.selection.has_value()) {
    return {EvaluationStatus::unsupported_crawler, std::nullopt};
  }
  if (!IsInContractRequestTarget(request_target)) {
    return {EvaluationStatus::invalid_request_target, std::nullopt};
  }
  return {EvaluationStatus::evaluated,
          detail::MatchAccessRules(impl_->token.rules, request_target)};
}

const std::optional<TokenSelection>& TokenMatcher::selection() const noexcept {
  return impl_->token.selection;
}

const ParsedPolicy& Policy::parsed() const noexcept {
  return impl_->parsed;
}

const std::vector<SitemapEntry>& Policy::sitemaps() const noexcept {
  return impl_->parser_ir.sitemaps();
}

const std::vector<CleanParamRule>& Policy::clean_params() const noexcept {
  return impl_->parser_ir.clean_params();
}

}  // namespace robotstxtyandex
