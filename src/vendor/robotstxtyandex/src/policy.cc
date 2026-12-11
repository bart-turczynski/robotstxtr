#include "robotstxtyandex/policy.h"

#include <memory>
#include <optional>
#include <utility>

#include "ascii.h"
#include "directive_lexer.h"
#include "parser_ir.h"
#include "physical_line_scanner.h"
#include "policy_engine.h"

namespace robotstxtyandex {

namespace {

ParsedPolicy Inventory(const detail::ParserIr& ir,
                       const detail::DirectiveLex& lex,
                       const detail::PhysicalLineScan& scan) {
  const auto raw_value = [&](std::size_t line) {
    const auto& physical = scan.lines()[line - 1];
    const auto payload = scan.bytes().substr(
        physical.start_offset, physical.end_offset - physical.start_offset);
    const auto start = payload.find(':') + 1;
    const auto end = payload.find('#', start);
    return std::string(payload.substr(start, end == std::string_view::npos
                                                ? end : end - start));
  };
  ParsedPolicy result;
  result.diagnostics = ir.diagnostics();
  for (const auto& group : ir.groups()) {
    ParsedGroup parsed_group{group.location.line, {}, {}};
    // Every consecutive declaration belongs to this stack, even an empty
    // declaration the selector deliberately does not retain as a crawler.
    for (std::size_t i = group.location.line - 1; i < lex.lines().size(); ++i) {
      const auto& line = lex.lines()[i];
      if (line.directive != detail::DirectiveType::user_agent) break;
      parsed_group.user_agents.push_back(
          {line.line, raw_value(line.line), line.value});
    }
    for (const auto& rule : group.rules) {
      parsed_group.rules.push_back(
          {rule.location.line, rule.type, raw_value(rule.location.line),
           rule.value});
    }
    result.groups.push_back(std::move(parsed_group));
  }
  for (const auto& line : lex.lines()) {
    std::optional<NonAccessType> type;
    if (line.directive == detail::DirectiveType::sitemap) {
      type = NonAccessType::sitemap;
    } else if (line.directive == detail::DirectiveType::clean_param) {
      type = NonAccessType::clean_param;
    } else if (line.directive == detail::DirectiveType::crawl_delay) {
      type = NonAccessType::crawl_delay;
    } else if (line.kind == detail::LexedLineKind::unknown_field &&
               detail::AsciiCaseEqual(line.field, "Host")) {
      type = NonAccessType::host;
    }
    if (type) {
      result.non_access_lines.push_back(
          {line.line, *type, raw_value(line.line), line.value});
    }
  }
  return result;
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
  const detail::PhysicalLineScan scan(body);
  const detail::DirectiveLex lex(scan);
  detail::ParserIr parser_ir(lex);
  std::vector<Diagnostic> diagnostics = parser_ir.diagnostics();
  ParsedPolicy inventory = Inventory(parser_ir, lex, scan);
  return {Policy(std::make_shared<Impl>(std::move(parser_ir),
                                        std::move(inventory))),
          std::move(diagnostics)};
}

MatchResult Policy::Evaluate(std::string_view crawler,
                             std::string_view request_target) const {
  return detail::EvaluateAccess(impl_->parser_ir, crawler, request_target);
}

CheckedEvaluationResult Policy::EvaluateChecked(
    std::string_view crawler, std::string_view request_target) const {
  return detail::EvaluateAccessChecked(impl_->parser_ir, crawler,
                                       request_target);
}

TokenEvaluationResult Policy::EvaluateToken(
    std::string_view product_token, std::string_view request_target) const {
  return detail::EvaluateAccessToken(impl_->parser_ir, product_token,
                                     request_target);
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
