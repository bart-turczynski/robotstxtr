#ifndef ROBOTSTXTYANDEX_SRC_DIRECTIVE_LEXER_H_
#define ROBOTSTXTYANDEX_SRC_DIRECTIVE_LEXER_H_

#include <cstddef>
#include <optional>
#include <string>
#include <utility>
#include <vector>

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
  std::size_t field_column = 0;
  std::size_t value_column = 0;
  std::optional<std::size_t> comment_column;
  std::string field;
  std::string value;

  // Named constructors keep the eight-field records unambiguous at each lex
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
                         std::optional<DirectiveType> directive,
                         std::size_t field_column, std::size_t value_column,
                         std::optional<std::size_t> comment_column,
                         std::string field, std::string value) {
    LexedLine result;
    result.line = line;
    result.kind = directive.has_value() ? LexedLineKind::directive
                                         : LexedLineKind::unknown_field;
    result.directive = directive;
    result.field_column = field_column;
    result.value_column = value_column;
    result.comment_column = comment_column;
    result.field = std::move(field);
    result.value = std::move(value);
    return result;
  }
};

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
