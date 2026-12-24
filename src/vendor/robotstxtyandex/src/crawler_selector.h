#ifndef ROBOTSTXTYANDEX_SRC_CRAWLER_SELECTOR_H_
#define ROBOTSTXTYANDEX_SRC_CRAWLER_SELECTOR_H_

#include <cstddef>
#include <optional>
#include <string_view>
#include <vector>

#include "access_matcher.h"
#include "parser_ir.h"
#include "robotstxtyandex/result.h"

namespace robotstxtyandex::detail {

enum class CrawlerProfile {
  yandex,
  yandex_additional_bot,
};

// Recognizes the evidence-backed public profile names using locale-independent
// ASCII case folding: `YandexBot` and its alias `Yandex` name the main indexing
// robot's profile (YDX-uawkbqtk), and `YandexAdditionalBot` names its own.
std::optional<CrawlerProfile> ParseCrawlerProfile(
    std::string_view crawler) noexcept;

// The one table of what each recorded profile selects, and the profile
// EvaluateToken reports. SelectAccessRules and EvaluateToken both read it, so
// the two paths cannot drift (YDX-vmsxfcsc).
// The switch behind it has no default: -Wswitch refuses a new CrawlerProfile
// that this table does not handle.
//
// AdditionalBot uses the explicit ranks in SPEC §8. Otherwise a value
// selects when it is an ASCII case-insensitive prefix of
// `identity` at least `min_prefix_length` bytes long. A `min_prefix_length`
// equal to `identity.size()` is whole-value equality. The longest selecting
// value wins, and every group declaring a value of that length is selected.
struct ProfileSelector {
  SelectionProfile profile;
  std::string_view identity;
  std::size_t min_prefix_length;
  bool wildcard_fallback;
};

ProfileSelector SelectorFor(CrawlerProfile profile) noexcept;

// The generic token mode (YDX-vmsxfcsc): whole-value equality with `token`,
// else `*`, else none. It inherits no profile's prefix widening.
ProfileSelector GenericSelector(std::string_view token) noexcept;

// Projects all access rules from the selected tier in physical file order.
// Returned views remain valid while groups remain alive.
std::vector<AccessRuleView> SelectAccessRules(
    const std::vector<Group>& groups, CrawlerProfile profile);

// RFC 9309 section 2.2.1 product-token identifier: 1*(ALPHA / "-" / "_"),
// ASCII only. The generic token mode (YDX-vmsxfcsc) accepts nothing else.
bool IsProductTokenIdentifier(std::string_view token) noexcept;

struct TokenRuleSelection {
  std::vector<AccessRuleView> rules;
  SelectionTier tier;
  std::vector<SelectedGroup> groups;
};

// Selects the groups declaring the highest ranking value under
// `selector`, else, when `selector.wildcard_fallback` holds, the `*` groups,
// else none, and reports the tier and every selected group in physical order,
// zero-rule groups included. The two tiers are never combined. Returned rule
// views remain valid while groups remain alive.
TokenRuleSelection SelectTokenAccessRules(const std::vector<Group>& groups,
                                          const ProfileSelector& selector);

}  // namespace robotstxtyandex::detail

#endif  // ROBOTSTXTYANDEX_SRC_CRAWLER_SELECTOR_H_
