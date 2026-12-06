#include "parser_ir.h"

#include <cstddef>
#include <optional>
#include <string>
#include <string_view>
#include <utility>
#include <vector>

#include "access_matcher.h"
#include "ascii.h"

namespace robotstxtyandex::detail {
namespace {

bool IsCanonicalAccessRule(std::string_view value) {
  return value.empty() || value.front() == '/' || value.front() == '*';
}

std::optional<CleanParamRule> ParseCleanParam(const LexedLine& line) {
  const std::string_view value = line.value;
  std::size_t parameters_end = 0;
  while (parameters_end < value.size() &&
         !IsSyntaxWhitespace(value[parameters_end])) {
    ++parameters_end;
  }
  if (parameters_end == 0) {
    return std::nullopt;
  }

  std::vector<std::string> parameters;
  const std::string_view parameter_list = value.substr(0, parameters_end);
  std::size_t parameter_start = 0;
  while (parameter_start <= parameter_list.size()) {
    const std::size_t separator = parameter_list.find('&', parameter_start);
    const std::size_t parameter_end =
        separator == std::string_view::npos ? parameter_list.size()
                                            : separator;
    if (parameter_end == parameter_start) {
      return std::nullopt;
    }
    parameters.emplace_back(parameter_list.substr(
        parameter_start, parameter_end - parameter_start));
    if (separator == std::string_view::npos) {
      break;
    }
    parameter_start = separator + 1;
  }

  std::size_t path_start = parameters_end;
  while (path_start < value.size() && IsSyntaxWhitespace(value[path_start])) {
    ++path_start;
  }

  std::optional<std::string> path_prefix;
  if (path_start < value.size()) {
    const std::string_view path = value.substr(path_start);
    if (path.front() != '/') {
      return std::nullopt;
    }
    for (const char byte : path) {
      if (IsSyntaxWhitespace(byte)) {
        return std::nullopt;
      }
    }
    path_prefix = std::string(path);
  }

  return CleanParamRule{line.line, std::move(parameters),
                        std::move(path_prefix)};
}

Diagnostic MakeDiagnostic(DiagnosticSeverity severity, DiagnosticCode code,
                          std::size_t line, std::size_t column,
                          std::string detail) {
  return Diagnostic{severity, code, SourceLocation{line, column},
                    std::move(detail)};
}

// Mutable state threaded through the per-directive handlers: the growing IR
// collections plus the cursor into the group currently accepting rules.
struct Accumulator {
  std::vector<Group>& groups;
  std::vector<SitemapEntry>& sitemaps;
  std::vector<CleanParamRule>& clean_params;
  std::vector<Diagnostic>& diagnostics;
  std::optional<std::size_t> current_group = std::nullopt;
  // True once any line other than `User-agent` follows the current group's
  // declarations, so the next `User-agent` opens a new group (Y5).
  bool user_agent_stack_ended = false;
};

void ConsumeUserAgent(Accumulator& acc, const LexedLine& line) {
  const bool opens_stack =
      !acc.current_group.has_value() || acc.user_agent_stack_ended;
  if (line.value.empty()) {
    acc.diagnostics.push_back(MakeDiagnostic(
        DiagnosticSeverity::error, DiagnosticCode::empty_user_agent, line.line,
        line.value_column, "user-agent value is empty"));
    if (opens_stack) {
      // No evidence covers an empty `User-agent:` that opens a stack. It
      // opens no group, so the rules after it stay orphan_directive, as
      // before Y8; no crawler selects them either way.
      acc.current_group.reset();
      acc.user_agent_stack_ended = false;
    }
    // Inside a stack an empty `User-agent:` joins it like any declaration
    // and keeps the group, but names no crawler, so no profile or token
    // selects it (Y8; ydx-y8-empty-user-agent).
    return;
  }
  if (opens_stack) {
    acc.groups.push_back({SourceLocation{line.line, line.field_column}, {}, {}});
    acc.current_group = acc.groups.size() - 1;
    acc.user_agent_stack_ended = false;
  }
  acc.groups[*acc.current_group].crawlers.push_back(
      {SourceLocation{line.line, line.value_column}, line.value});
}

void ConsumeAccessRule(Accumulator& acc, const LexedLine& line) {
  if (!acc.current_group.has_value()) {
    acc.diagnostics.push_back(MakeDiagnostic(
        DiagnosticSeverity::error, DiagnosticCode::orphan_directive, line.line,
        line.field_column, "access rule has no preceding user-agent"));
    return;
  }
  if (!IsCanonicalAccessRule(line.value)) {
    acc.diagnostics.push_back(MakeDiagnostic(
        DiagnosticSeverity::error, DiagnosticCode::invalid_rule, line.line,
        line.value_column,
        "access rule must be empty or begin with '/' or '*'"));
    return;
  }
  const RuleType type = *line.directive == DirectiveType::allow
                            ? RuleType::allow
                            : RuleType::disallow;
  acc.groups[*acc.current_group].rules.push_back(
      {SourceLocation{line.line, line.value_column}, type, line.value});
  // The rule is kept, but it is compared as written with a normalized
  // target, so some spellings can never match (SPEC section 9.1).
  if (const std::optional<UnmatchableRuleByte> dead =
          FindUnmatchableRuleByte(line.value)) {
    std::string detail = "access rule can never match: ";
    switch (dead->reason) {
      case UnmatchableReason::raw_non_ascii:
        detail += "raw byte >= 0x80; write it as an upper-case %HH escape";
        break;
      case UnmatchableReason::unreserved_escape:
        detail += "escaped unreserved character; write the character itself";
        break;
      case UnmatchableReason::lower_case_escape:
        detail += "lower-case escape digits; write them in upper case";
        break;
    }
    acc.diagnostics.push_back(MakeDiagnostic(
        DiagnosticSeverity::warning, DiagnosticCode::unmatchable_rule,
        line.line, line.value_column + dead->offset, std::move(detail)));
  }
}

void ConsumeSitemap(Accumulator& acc, const LexedLine& line) {
  if (line.value.empty()) {
    acc.diagnostics.push_back(MakeDiagnostic(
        DiagnosticSeverity::error, DiagnosticCode::invalid_rule, line.line,
        line.value_column, "sitemap value is empty"));
    return;
  }
  acc.sitemaps.push_back({line.line, line.value});
}

void ConsumeCleanParam(Accumulator& acc, const LexedLine& line) {
  std::optional<CleanParamRule> rule = ParseCleanParam(line);
  if (!rule.has_value()) {
    acc.diagnostics.push_back(MakeDiagnostic(
        DiagnosticSeverity::error, DiagnosticCode::invalid_rule, line.line,
        line.value_column, "clean-param value does not use canonical syntax"));
    return;
  }
  acc.clean_params.push_back(std::move(*rule));
}

void ConsumeCrawlDelay(Accumulator& acc, const LexedLine& line) {
  acc.diagnostics.push_back(MakeDiagnostic(
      DiagnosticSeverity::warning, DiagnosticCode::ignored_directive, line.line,
      line.field_column, "crawl-delay is ignored"));
}

}  // namespace

ParserIr::ParserIr(const DirectiveLex& lex) {
  Accumulator acc{groups_, sitemaps_, clean_params_, diagnostics_};

  for (const LexedLine& line : lex.lines()) {
    // Any line that is not a `User-agent` declaration, including a blank,
    // comment, malformed or unknown line and a rejected access rule, ends the
    // stacked declarations but not the group: later rules still join it
    // (Y5; ydx-y5-stack-ended-by-non-agent-line and ydx-sgb-*).
    if (line.kind != LexedLineKind::directive ||
        *line.directive != DirectiveType::user_agent) {
      acc.user_agent_stack_ended = true;
    }
    if (line.kind == LexedLineKind::blank ||
        line.kind == LexedLineKind::comment) {
      continue;
    }
    if (line.kind == LexedLineKind::malformed) {
      acc.diagnostics.push_back(MakeDiagnostic(
          DiagnosticSeverity::error, DiagnosticCode::malformed_line, line.line,
          line.field_column, "line is not a valid directive"));
      continue;
    }
    if (line.kind == LexedLineKind::unknown_field) {
      acc.diagnostics.push_back(MakeDiagnostic(
          DiagnosticSeverity::warning, DiagnosticCode::unsupported_directive,
          line.line, line.field_column, "directive is not supported"));
      continue;
    }

    switch (*line.directive) {
      case DirectiveType::user_agent:
        ConsumeUserAgent(acc, line);
        break;
      case DirectiveType::allow:
      case DirectiveType::disallow:
        ConsumeAccessRule(acc, line);
        break;
      case DirectiveType::sitemap:
        ConsumeSitemap(acc, line);
        break;
      case DirectiveType::clean_param:
        ConsumeCleanParam(acc, line);
        break;
      case DirectiveType::crawl_delay:
        ConsumeCrawlDelay(acc, line);
        break;
    }
  }
}

}  // namespace robotstxtyandex::detail
