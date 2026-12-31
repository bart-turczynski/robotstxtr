#ifndef ROBOTSTXTYANDEX_SRC_DIRECTIVE_LEXER_H_
#define ROBOTSTXTYANDEX_SRC_DIRECTIVE_LEXER_H_

#include <cstddef>
#include <optional>
#include <string>
#include <string_view>
#include <utility>
#include <vector>

#include "ascii.h"
#include "physical_line_scanner.h"

namespace robotstxtyandex::detail {

enum class DirectiveType {
  user_agent,
  allow,
  disallow,
  sitemap,
  clean_param,
  crawl_delay,
};

enum class LexedLineKind {
  blank,
  comment,
  directive,
  unknown_field,
  malformed,
};

struct LexedLine {
  std::size_t line = 0;
  LexedLineKind kind = LexedLineKind::blank;
  std::optional<DirectiveType> directive;
  // A `Host` line. Its kind stays unknown_field: the inventory lists the line,
  // and the diagnostics report it like any unsupported directive.
  bool is_host = false;
  std::size_t field_column = 0;
  std::size_t value_column = 0;
  std::optional<std::size_t> comment_column;
  std::string field;
  // A field line's bytes after the colon, up to the comment or the line end,
  // with all padding.
  std::string raw_value;

  // The raw value without the SP and HTAB around it, as a view of `raw_value`:
  // the line holds these bytes once.
  std::string_view value() const noexcept {
    std::string_view result = raw_value;
    while (!result.empty() && IsSyntaxWhitespace(result.front())) {
      result.remove_prefix(1);
    }
    while (!result.empty() && IsSyntaxWhitespace(result.back())) {
      result.remove_suffix(1);
    }
    return result;
  }

  // Named constructors keep the records unambiguous at each lex
  // site. A present comment_column classifies an otherwise-empty line as a
  // comment; a present directive classifies a field line as a known directive.
  static LexedLine Empty(std::size_t line,
                         std::optional<std::size_t> comment_column) {
    LexedLine result;
    result.line = line;
    result.kind =
        comment_column.has_value() ? LexedLineKind::comment : LexedLineKind::blank;
    result.comment_column = comment_column;
    return result;
  }

  static LexedLine Malformed(std::size_t line, std::size_t field_column,
                             std::optional<std::size_t> comment_column,
                             std::string content) {
    LexedLine result;
    result.line = line;
    result.kind = LexedLineKind::malformed;
    result.field_column = field_column;
    result.comment_column = comment_column;
    result.field = std::move(content);
    return result;
  }

  static LexedLine Field(std::size_t line,
                         std::optional<DirectiveType> directive, bool is_host,
                         std::size_t field_column, std::size_t value_column,
                         std::optional<std::size_t> comment_column,
                         std::string field, std::string raw_value) {
    LexedLine result;
    result.line = line;
    result.kind = directive.has_value() ? LexedLineKind::directive
                                         : LexedLineKind::unknown_field;
    result.directive = directive;
    result.is_host = is_host;
    result.field_column = field_column;
    result.value_column = value_column;
    result.comment_column = comment_column;
    result.field = std::move(field);
    result.raw_value = std::move(raw_value);
    return result;
  }
};

// Whether `line` ends a run of stacked `User-agent` declarations, so that a
// later one opens a new group (Y5). Only another `User-agent` and a line whose
// content holds no colon do not: the tester skips the latter as if it were not
// there. A line that starts with a colon is malformed too, but no evidence
// covers it, so it ends the stack like any other line with a colon.
inline bool EndsUserAgentStack(const LexedLine& line) {
  if (line.directive == DirectiveType::user_agent) return false;
  return line.kind != LexedLineKind::malformed ||
         line.field.find(':') != std::string::npos;
}

// Produces owning, source-located line classifications from an exact physical
// line scan. Field matching is ASCII-only and locale-independent. Unknown or
// malformed lines remain in the result for later diagnostics but do not stop
// lexing of subsequent lines.
class DirectiveLex {
 public:
  explicit DirectiveLex(const PhysicalLineScan& scan);

  const std::vector<LexedLine>& lines() const noexcept { return lines_; }

 private:
  std::vector<LexedLine> lines_;
};

}  // namespace robotstxtyandex::detail

#endif  // ROBOTSTXTYANDEX_SRC_DIRECTIVE_LEXER_H_
