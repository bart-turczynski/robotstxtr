#ifndef ROBOTSTXTYANDEX_POLICY_H_
#define ROBOTSTXTYANDEX_POLICY_H_

#include <memory>
#include <string_view>
#include <vector>

#include "robotstxtyandex/diagnostic.h"
#include "robotstxtyandex/metadata.h"
#include "robotstxtyandex/parsed_policy.h"
#include "robotstxtyandex/result.h"

namespace robotstxtyandex {

struct ParseResult;

class Policy {
 public:
  Policy(const Policy&) noexcept;
  Policy(Policy&&) noexcept;
  Policy& operator=(const Policy&) noexcept;
  Policy& operator=(Policy&&) noexcept;
  ~Policy();

  static ParseResult Parse(std::string_view body);

  // `request_target` is the original HTTP request-target byte sequence: it
  // begins with '/', includes any query string, and EXCLUDES the fragment.
  //
  // Stripping the fragment is the CALLER'S responsibility.
  // Since 0.3.0 it IS checked; through 0.2.0 it was not.
  // All three request-target preconditions are reported alike: an
  // empty target, a target not beginning with '/', and a target carrying an
  // unencoded '#' each make `Evaluate` fail open with `default_allow` and
  // `EvaluateChecked` return `invalid_request_target` without a decision
  // payload. Passing `/a#b` yields an error, not a confident decision.
  //
  // Only the UNENCODED delimiter is out of contract. A percent-encoded `%23`
  // is an ordinary path byte, in contract on every code path, and is never
  // treated as a fragment.
  //
  // See docs/API.md, "The fragment exclusion is a detected precondition".
  MatchResult Evaluate(std::string_view crawler,
                       std::string_view request_target) const;

  CheckedEvaluationResult EvaluateChecked(
      std::string_view crawler, std::string_view request_target) const;

  // The generic token mode (since 0.3.0, YDX-vmsxfcsc). It accepts any
  // product token in RFC 9309 section 2.2.1's grammar, 1*(ALPHA / "-" / "_").
  // `YandexBot` (alias `Yandex`) and `YandexAdditionalBot`, compared ASCII
  // case-insensitively, keep their recorded profiles and give exactly
  // `EvaluateChecked`'s status and match. Any other identifier selects the groups naming it (whole value,
  // ASCII case-insensitive), else the `*` groups, else none: project
  // behavior, not observed Yandex behavior. A token outside the grammar is
  // `unsupported_crawler`, checked before the request target. `selection` is
  // present exactly when the status is `evaluated`.
  //
  // See docs/API.md, "Token evaluation".
  TokenEvaluationResult EvaluateToken(std::string_view product_token,
                                      std::string_view request_target) const;

  // Immutable owning parse inventory; see parsed_policy.h for byte and line
  // semantics. The reference stays valid until this policy is assigned or
  // destroyed. Copies may share it; concurrent reads are safe.
  const ParsedPolicy& parsed() const noexcept;

  const std::vector<SitemapEntry>& sitemaps() const noexcept;
  const std::vector<CleanParamRule>& clean_params() const noexcept;

 private:
  struct Impl;
  explicit Policy(std::shared_ptr<const Impl> impl) noexcept;

  std::shared_ptr<const Impl> impl_;
};

struct ParseResult {
  Policy policy;
  std::vector<Diagnostic> diagnostics;
};

}  // namespace robotstxtyandex

#endif  // ROBOTSTXTYANDEX_POLICY_H_
