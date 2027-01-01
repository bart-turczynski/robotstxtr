#ifndef ROBOTSTXTBING_POLICY_H_
#define ROBOTSTXTBING_POLICY_H_

#include <memory>
#include <string_view>
#include <vector>

#include "robotstxtbing/export.h"
#include "robotstxtbing/metadata.h"

namespace robotstxtbing {

struct ParseResult;
struct EvaluationResult;
struct TokenEvaluationResult;
struct TokenSelection;
struct ParseInventory;
enum class SelectionProfile;

// One product token's rules in one body, picked and compiled once, for matching
// many request targets (spec 6.2). Made by Policy::PrepareToken. For
// every target,
//   * Evaluate(target) equals the status and decision of
//     Policy::EvaluateToken(token, target), limits included; and
//   * when that status is `evaluated`, *selection() equals its selection.
// Each call to Evaluate stands alone and keeps no state, so a caller can stop
// between two targets, and concurrent calls are data-race free.
class ROBOTSTXTBING_EXPORT TokenEvaluator {
 public:
  // As for Policy, a moved-from evaluator keeps its value.
  TokenEvaluator(const TokenEvaluator&) noexcept;
  TokenEvaluator(TokenEvaluator&&) noexcept;
  TokenEvaluator& operator=(const TokenEvaluator&) noexcept;
  TokenEvaluator& operator=(TokenEvaluator&&) noexcept;
  ~TokenEvaluator();

  EvaluationResult Evaluate(std::string_view request_target) const;

  // The groups the token selects; they don't depend on the target. Null iff the
  // token is outside RFC 9309's grammar, when every Evaluate returns
  // unsupported_profile. Valid until this evaluator is destroyed or assigned.
  const TokenSelection* selection() const noexcept;

 private:
  friend class Policy;
  struct Impl;
  explicit TokenEvaluator(std::shared_ptr<const Impl> impl) noexcept;

  std::shared_ptr<const Impl> impl_;
};

class ROBOTSTXTBING_EXPORT Policy {
 public:
  // Moves are value-preserving (BING-vqhmiddi): a moved-from Policy keeps its
  // value and behaves as a copy.
  Policy(const Policy&) noexcept;
  Policy(Policy&&) noexcept;
  Policy& operator=(const Policy&) noexcept;
  Policy& operator=(Policy&&) noexcept;
  ~Policy();

  static ParseResult Parse(std::string_view body);

  EvaluationResult Evaluate(std::string_view product_token,
                            std::string_view request_target) const;

  // The generic token mode (BING-qbleilcu): any RFC 9309 product token. A
  // recorded token (bingbot, adidxbot) gives exactly Evaluate's result; any other
  // token selects exact_else_wildcard as project_behavior. A token outside
  // 1*(ALPHA / "-" / "_") returns unsupported_profile.
  TokenEvaluationResult EvaluateToken(std::string_view product_token,
                                      std::string_view request_target) const;

  // The token's rules, ready to match any number of targets. EvaluateToken
  // picks and compiles them again on each call. The evaluator keeps the parsed
  // body alive, so it can outlive this Policy, and it needs memory in step with
  // the size of the token's rules: a caller with many tokens should not keep
  // one evaluator for each.
  TokenEvaluator PrepareToken(std::string_view product_token) const;

  // Both are read with the correctly spelled field names only, whatever the
  // profile: a misspelled `User agent` line (below) is never one of a
  // Crawl-delay's group agents.
  const std::vector<SitemapEntry>& sitemaps() const noexcept;
  const std::vector<CrawlDelayEntry>& crawl_delays() const noexcept;

  // The parse inventory (BING-wkcgovqr): this library's groups, rules (raw
  // value bytes, line, status) and non-access lines, in file order. Defined in
  // robotstxtbing/inventory.h, which states the line numbering. Built once by
  // Parse; the reference stays valid like the metadata accessors'. A body over
  // a parse limit gets no Policy, and so no inventory.
  //
  // inventory() uses canonical syntax. The named profiles also obey the
  // spellings, colon-less forms and colons in a path of spec 9.2.4, and bingbot the bare
  // `User-agent:` line of spec 9.3 rule 3a. inventory(profile)
  // is the reading Evaluate and EvaluateToken use for that profile. It is
  // the same object as inventory() for generic_token and when the body
  // contains no additional form the profile obeys and, for bingbot, no bare
  // `User-agent:` line, whether or not that line ends a group.
  const ParseInventory& inventory() const noexcept;
  const ParseInventory& inventory(SelectionProfile profile) const noexcept;

 private:
  struct Impl;
  explicit Policy(std::shared_ptr<const Impl> impl) noexcept;

  std::shared_ptr<const Impl> impl_;
};

}  // namespace robotstxtbing

#endif  // ROBOTSTXTBING_POLICY_H_
