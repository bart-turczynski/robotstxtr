#include "crawler_selector.h"

#include <cstddef>
#include <optional>
#include <string_view>
#include <utility>
#include <vector>

#include "ascii.h"

namespace robotstxtyandex::detail {
namespace {

// The identity of Yandex's main indexing robot. Its selection is modelled as
// prefixes of this string, at least `Yandex` long (SPEC.md section 8,
// YDX-uawkbqtk). A longer prefix ranks higher.
std::size_t YandexBotRank(std::string_view value) noexcept {
  constexpr std::string_view kIdentity = "YandexBot/3.0";
  constexpr std::size_t kMinPrefixLength = 6;  // `Yandex`
  const bool selects =
      value.size() >= kMinPrefixLength && value.size() <= kIdentity.size() &&
      AsciiCaseEqual(value, kIdentity.substr(0, value.size()));
  return selects ? value.size() : 0;
}

// SPEC.md section 8: only the complete version outranked a bare name in pairs.
std::size_t YandexAdditionalBotRank(std::string_view value) noexcept {
  if (AsciiCaseEqual(value, "YandexAdditionalBot/1.0")) {
    return 2;
  }
  for (const std::string_view name :
       {"YandexAdditional", "YandexAdditionalBot", "YandexAdditional/",
        "YandexAdditional/1.0", "YandexAdditionalBot/", "YandexAdditionalBot/1",
        "YandexAdditionalBot/1."}) {
    if (AsciiCaseEqual(value, name)) {
      return 1;
    }
  }
  return 0;
}

// The rank by which a `User-agent` value selects, or 0 when it does not. The
// one table of what each profile selects, for every evaluation path. The switch
// has no default: -Wswitch refuses a new SelectionProfile that it does not
// handle.
std::size_t SelectionRank(SelectionProfile profile, std::string_view token,
                          std::string_view value) noexcept {
  switch (profile) {
    case SelectionProfile::yandex_profile:
      return YandexBotRank(value);
    case SelectionProfile::yandex_additional_bot_profile:
      return YandexAdditionalBotRank(value);
    case SelectionProfile::generic_token:
      break;
  }
  // `generic_token` lands here: the whole value equals the token, and no
  // profile's prefixes count. No std::abort() for an out-of-range value: an R
  // package that vendors this library fails `R CMD check` on any object that
  // references abort (YDX-kguojnrj).
  return AsciiCaseEqual(value, token) ? 1 : 0;
}

bool IsProductTokenIdentifier(std::string_view token) noexcept {
  if (token.empty()) {
    return false;
  }
  for (const char byte : token) {
    const bool identifier = (byte >= 'A' && byte <= 'Z') ||
                            (byte >= 'a' && byte <= 'z') || byte == '-' ||
                            byte == '_';
    if (!identifier) {
      return false;
    }
  }
  return true;
}

}  // namespace

std::optional<RecognizedToken> RecognizeToken(std::string_view token,
                                              TokenMode mode) noexcept {
  // A recorded profile name keeps its profile in the generic mode too.
  if (AsciiCaseEqual(token, "YandexBot") || AsciiCaseEqual(token, "Yandex")) {
    return RecognizedToken(SelectionProfile::yandex_profile, token);
  }
  if (AsciiCaseEqual(token, "YandexAdditionalBot")) {
    return RecognizedToken(SelectionProfile::yandex_additional_bot_profile,
                           token);
  }
  if (mode == TokenMode::any_identifier && IsProductTokenIdentifier(token)) {
    return RecognizedToken(SelectionProfile::generic_token, token);
  }
  return std::nullopt;
}

SelectedRules SelectRules(const std::vector<Group>& groups,
                          const RecognizedToken& token) {
  SelectedRules result{{token.profile_, SelectionTier::none, {}}, {}};
  const auto rank = [&token](const CrawlerToken& crawler) {
    return SelectionRank(token.profile_, token.token_, crawler.value);
  };

  // Zero means no named match. Only a higher rank suppresses a group.
  std::size_t best = 0;
  bool has_wildcard = false;
  for (const Group& group : groups) {
    for (const CrawlerToken& crawler : group.crawlers) {
      const std::size_t crawler_rank = rank(crawler);
      if (crawler_rank > best) {
        best = crawler_rank;
      }
      has_wildcard = has_wildcard || crawler.value == "*";
    }
  }

  if (best > 0) {
    result.selection.tier = SelectionTier::named;
  } else if (has_wildcard &&
             token.profile_ !=
                 SelectionProfile::yandex_additional_bot_profile) {
    result.selection.tier = SelectionTier::wildcard;
  } else {
    return result;
  }

  for (const Group& group : groups) {
    SelectedGroup selected{group.location.line, {}};
    for (const CrawlerToken& crawler : group.crawlers) {
      const bool qualifies = result.selection.tier == SelectionTier::named
                                 ? rank(crawler) == best
                                 : crawler.value == "*";
      if (qualifies) {
        selected.qualifying_user_agent_lines.push_back(crawler.location.line);
      }
    }
    if (!selected.qualifying_user_agent_lines.empty()) {
      for (const AccessRule& rule : group.rules) {
        result.rules.push_back({rule.location.line, rule.type, rule.value});
      }
      result.selection.groups.push_back(std::move(selected));
    }
  }
  return result;
}

}  // namespace robotstxtyandex::detail
