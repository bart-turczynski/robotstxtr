#include "crawler_selector.h"

#include <cstddef>
#include <string_view>
#include <utility>
#include <vector>

#include "ascii.h"

namespace robotstxtyandex::detail {
namespace {

// The identity of Yandex's main indexing robot. Its selection is modelled as
// prefixes of this string, at least `Yandex` long (SPEC.md section 8,
// YDX-uawkbqtk).
constexpr std::string_view kYandexBotIdentity = "YandexBot/3.0";
constexpr std::size_t kYandexBotMinPrefixLength = 6;  // `Yandex`
constexpr std::string_view kYandexAdditionalBotToken = "YandexAdditionalBot";

// The rank by which `value` selects under `selector`, or 0 when it does not.
std::size_t SelectionRank(std::string_view value,
                          const ProfileSelector& selector) noexcept {
  if (selector.profile == SelectionProfile::yandex_additional_bot_profile) {
    // SPEC §8: only this complete version outranked a bare name in pairs.
    if (AsciiCaseEqual(value, "YandexAdditionalBot/1.0")) {
      return 2;
    }
    for (const auto name : {"YandexAdditional", "YandexAdditionalBot",
                            "YandexAdditional/", "YandexAdditional/1.0",
                            "YandexAdditionalBot/", "YandexAdditionalBot/1",
                            "YandexAdditionalBot/1."}) {
      if (AsciiCaseEqual(value, name)) {
        return 1;
      }
    }
    return 0;
  }
  if (value.size() < selector.min_prefix_length ||
      value.size() > selector.identity.size()) {
    return 0;
  }
  if (!AsciiCaseEqual(value, selector.identity.substr(0, value.size()))) {
    return 0;
  }
  return value.size();
}

void AppendRules(const Group& group, std::vector<AccessRuleView>* rules) {
  for (const AccessRule& rule : group.rules) {
    rules->push_back({rule.location.line, rule.type, rule.value});
  }
}

}  // namespace

std::optional<CrawlerProfile> ParseCrawlerProfile(
    std::string_view crawler) noexcept {
  if (AsciiCaseEqual(crawler, "YandexBot") ||
      AsciiCaseEqual(crawler, "Yandex")) {
    return CrawlerProfile::yandex;
  }
  if (AsciiCaseEqual(crawler, kYandexAdditionalBotToken)) {
    return CrawlerProfile::yandex_additional_bot;
  }
  return std::nullopt;
}

ProfileSelector SelectorFor(CrawlerProfile profile) noexcept {
  switch (profile) {
    case CrawlerProfile::yandex_additional_bot:
      return {SelectionProfile::yandex_additional_bot_profile,
              kYandexAdditionalBotToken, kYandexAdditionalBotToken.size(),
              false};
    case CrawlerProfile::yandex:
      break;
  }
  // `yandex` lands here. No std::abort() for an out-of-range value: an R
  // package that vendors this library fails `R CMD check` on any object that
  // references abort (YDX-kguojnrj).
  return {SelectionProfile::yandex_profile, kYandexBotIdentity,
          kYandexBotMinPrefixLength, true};
}

ProfileSelector GenericSelector(std::string_view token) noexcept {
  return {SelectionProfile::generic_token, token, token.size(), true};
}

std::vector<AccessRuleView> SelectAccessRules(
    const std::vector<Group>& groups, CrawlerProfile profile) {
  return SelectTokenAccessRules(groups, SelectorFor(profile)).rules;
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

TokenRuleSelection SelectTokenAccessRules(const std::vector<Group>& groups,
                                          const ProfileSelector& selector) {
  TokenRuleSelection selection{{}, SelectionTier::none, {}};

  // Zero means no named match. Only a higher rank suppresses a group.
  std::size_t best = 0;
  for (const Group& group : groups) {
    for (const CrawlerToken& crawler : group.crawlers) {
      const std::size_t rank = SelectionRank(crawler.value, selector);
      if (rank > best) {
        best = rank;
      }
    }
  }

  bool has_wildcard = false;
  if (best == 0 && selector.wildcard_fallback) {
    for (const Group& group : groups) {
      for (const CrawlerToken& crawler : group.crawlers) {
        if (crawler.value == "*") {
          has_wildcard = true;
        }
      }
    }
  }
  if (best > 0) {
    selection.tier = SelectionTier::named;
  } else if (has_wildcard) {
    selection.tier = SelectionTier::wildcard;
  } else {
    return selection;
  }

  for (const Group& group : groups) {
    SelectedGroup selected{group.location.line, {}};
    for (const CrawlerToken& crawler : group.crawlers) {
      const bool qualifies =
          selection.tier == SelectionTier::named
              ? SelectionRank(crawler.value, selector) == best
              : crawler.value == "*";
      if (qualifies) {
        selected.qualifying_user_agent_lines.push_back(crawler.location.line);
      }
    }
    if (!selected.qualifying_user_agent_lines.empty()) {
      AppendRules(group, &selection.rules);
      selection.groups.push_back(std::move(selected));
    }
  }
  return selection;
}

}  // namespace robotstxtyandex::detail
