#ifndef ROBOTSTXTYANDEX_PARSED_POLICY_H_
#define ROBOTSTXTYANDEX_PARSED_POLICY_H_

#include <cstddef>
#include <string>
#include <vector>

#include "robotstxtyandex/diagnostic.h"
#include "robotstxtyandex/result.h"

namespace robotstxtyandex {

struct ParsedUserAgent {
  std::size_t line;
  std::string raw_value;
  std::string value;
};

struct ParsedAccessRule {
  std::size_t line;
  RuleType type;
  std::string raw_value;
  std::string value;
};

struct ParsedGroup {
  std::size_t start_line;
  std::vector<ParsedUserAgent> user_agents;
  std::vector<ParsedAccessRule> rules;
};

enum class NonAccessType { sitemap, clean_param, host, crawl_delay };

struct ParsedNonAccessLine {
  std::size_t line;
  NonAccessType type;
  std::string raw_value;
  std::string value;
};

// Owning inventory of this core's parse, in file order within each vector.
// Groups include empty declarations inside an existing stack, but not empty
// declarations that open no group. Rules include only retained access rules,
// including empty and unmatchable rules; rejected/orphan rules have diagnostics.
// Membership is containment in ParsedGroup; start_line joins SelectedGroup.
// Non-access lines include invalid values and ignored directives. Host is
// inventoried but remains unsupported, with its existing diagnostic.
//
// raw_value is every byte after ':' and before the first '#' or line end,
// including SP/HTAB padding, excluding the comment and line terminator. value
// is the lexer value after trimming SP/HTAB: rules match on these exact bytes,
// without decoding or case folding (empty Disallow has its existing special
// access effect). No Unicode validation or normalization is performed.
//
// Lines are one-based physical lines: LF, CRLF and bare CR each end one line;
// CR CR LF ends two. An initial UTF-8 BOM is skipped without adding a line;
// a final unterminated line is counted, with no phantom line after a terminator.
// Diagnostics retain the parser's order and one-based byte columns.
struct ParsedPolicy {
  std::vector<ParsedGroup> groups;
  std::vector<ParsedNonAccessLine> non_access_lines;
  std::vector<Diagnostic> diagnostics;
};

}  // namespace robotstxtyandex

#endif  // ROBOTSTXTYANDEX_PARSED_POLICY_H_
