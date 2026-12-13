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
struct ParseInventory;
enum class SelectionProfile;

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
  // inventory() knows the correctly spelled field names only. The bingbot and
  // adidxbot profiles also obey a few exact misspellings (`Disalow`,
  // `User agent`; BING-rmlmuqxr), each on the profile it was observed on, so
  // they can read a body differently: inventory(profile) is the reading
  // Evaluate and EvaluateToken use for that profile. It is the same object as
  // inventory() for `generic_token`, and for a body holding no misspelling the
  // profile obeys.
  const ParseInventory& inventory() const noexcept;
  const ParseInventory& inventory(SelectionProfile profile) const noexcept;

 private:
  struct Impl;
  explicit Policy(std::shared_ptr<const Impl> impl) noexcept;

  std::shared_ptr<const Impl> impl_;
};

}  // namespace robotstxtbing

#endif  // ROBOTSTXTBING_POLICY_H_
