#ifndef ROBOTSTXTYANDEX_SRC_CRAWLER_SELECTOR_H_
#define ROBOTSTXTYANDEX_SRC_CRAWLER_SELECTOR_H_

#include <optional>
#include <string_view>
#include <vector>

#include "access_matcher.h"
#include "parser_ir.h"
#include "robotstxtyandex/result.h"

namespace robotstxtyandex::detail {

// Which crawler names an evaluation accepts.
enum class TokenMode {
  // Only the evidence-backed profile names: `YandexBot`, its alias `Yandex`
  // (YDX-uawkbqtk) and `YandexAdditionalBot`, in any ASCII case.
  recorded_profiles,
  // The generic token mode (YDX-vmsxfcsc): also any other RFC 9309 section
  // 2.2.1 identifier, 1*(ALPHA / "-" / "_").
  any_identifier,
};

struct SelectedRules;

// A crawler name that a mode accepts, and with it how groups are selected. It
// views the name's bytes, which must outlive it.
class RecognizedToken {
 private:
  friend std::optional<RecognizedToken> RecognizeToken(std::string_view token,
                                                       TokenMode mode) noexcept;
  friend SelectedRules SelectRules(const std::vector<Group>& groups,
                                   const RecognizedToken& token);

  RecognizedToken(SelectionProfile profile, std::string_view token) noexcept
      : profile_(profile), token_(token) {}

  SelectionProfile profile_;
  std::string_view token_;
};

// Recognizes `token` in `mode`, or returns nothing for an unsupported one. A
// recorded profile name gives the same value in both modes.
std::optional<RecognizedToken> RecognizeToken(std::string_view token,
                                              TokenMode mode) noexcept;

// What a token selects. The rules are those of the selected groups in file
// order; they view the groups they came from.
struct SelectedRules {
  TokenSelection selection;
  std::vector<AccessRuleView> rules;
};

// Selects the groups declaring the value that ranks highest for `token`, else,
// except for AdditionalBot, the `*` groups, else none. The two tiers are never
// combined. The selection lists every selected group in file order, groups
// without rules included.
SelectedRules SelectRules(const std::vector<Group>& groups,
                          const RecognizedToken& token);

}  // namespace robotstxtyandex::detail

#endif  // ROBOTSTXTYANDEX_SRC_CRAWLER_SELECTOR_H_
