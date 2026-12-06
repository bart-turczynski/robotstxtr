#ifndef ROBOTSTXTYANDEX_DIAGNOSTIC_H_
#define ROBOTSTXTYANDEX_DIAGNOSTIC_H_

#include <cstddef>
#include <string>

namespace robotstxtyandex {

enum class DiagnosticSeverity {
  warning,
  error,
};

enum class DiagnosticCode {
  malformed_line,
  orphan_directive,
  empty_user_agent,
  invalid_rule,
  unsupported_directive,
  ignored_directive,
  // Reserved, not emitted in the 0.1.0/0.2.0 profile. Per SPEC section 11 the
  // library promotes no executable rule-count or length limit yet; this code
  // exists so a future safety limit can surface without an ABI change, and
  // MUST NOT silently yield a more restrictive crawl decision when it does.
  implementation_limit,
  // Since 0.3.0 (YDX-vgomfspr). A warning for a kept access rule that can
  // never match, because the evaluator compares rules as written against a
  // normalized request target (SPEC section 9.1): the rule holds a raw byte
  // >= 0x80, an escape with a lower-case hex digit, or an escape of an
  // RFC 3986 unreserved character. Project behavior; the location is the
  // first such byte. Appended last so earlier enumerator values are unchanged.
  unmatchable_rule,
};

struct SourceLocation {
  std::size_t line;    // One-based physical line.
  std::size_t column;  // One-based byte column.
};

struct Diagnostic {
  DiagnosticSeverity severity;
  DiagnosticCode code;
  SourceLocation location;
  std::string detail;
};

}  // namespace robotstxtyandex

#endif  // ROBOTSTXTYANDEX_DIAGNOSTIC_H_
