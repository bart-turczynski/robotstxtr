#include "access_matcher.h"

#include <optional>
#include <string>
#include <vector>

namespace robotstxtyandex::detail {
namespace {

struct Candidate {
  const AccessRuleView* rule;
  std::size_t specificity;
  bool allows;
  bool effective_empty_disallow;
};

// Selects the winning rule across three tiers. The first two encode documented,
// cross-engine robots.txt semantics (RFC 9309; matched by Google/Bing/Yandex);
// the third is an internal determinism device with no compatibility claim.
bool IsBetter(const Candidate& candidate, const Candidate& winner) {
  // Tier 1 — most specific (longest) match wins. Standardized: RFC 9309 selects
  // the rule with the longest matching pattern.
  if (candidate.specificity != winner.specificity) {
    return candidate.specificity > winner.specificity;
  }
  // Tier 2 — on equal specificity, Allow beats Disallow. Standardized: RFC 9309
  // resolves an Allow/Disallow tie in favor of the least restrictive rule.
  if (candidate.allows != winner.allows) {
    return candidate.allows;
  }
  // Tier 3 — truly indistinguishable rules (same specificity, same allow/deny)
  // keep the first physical line. No spec defines this case, because two such
  // rules have no observable behavioral difference to be compatible with; we
  // pin earliest-line only to keep the mapping deterministic. This is an
  // internal fallback, NOT a Yandex compatibility claim.
  return candidate.rule->line < winner.rule->line;
}

std::optional<std::size_t> FindLiteral(std::string_view bytes,
                                       std::string_view literal,
                                       std::size_t begin,
                                       std::size_t end) {
  if (literal.empty()) {
    return begin;
  }
  if (begin > end || literal.size() > end - begin) {
    return std::nullopt;
  }

  // Knuth-Morris-Pratt keeps a failed wildcard segment search linear even for
  // long repeated prefixes such as "aaaa...ab" against "aaaa...ac".
  std::vector<std::size_t> prefix(literal.size());
  for (std::size_t index = 1, matched = 0; index < literal.size(); ++index) {
    while (matched != 0 && literal[index] != literal[matched]) {
      matched = prefix[matched - 1];
    }
    if (literal[index] == literal[matched]) {
      ++matched;
    }
    prefix[index] = matched;
  }

  for (std::size_t index = begin, matched = 0; index < end; ++index) {
    while (matched != 0 && bytes[index] != literal[matched]) {
      matched = prefix[matched - 1];
    }
    if (bytes[index] == literal[matched]) {
      ++matched;
    }
    if (matched == literal.size()) {
      return index + 1 - literal.size();
    }
  }
  return std::nullopt;
}

constexpr char kUpperHex[] = "0123456789ABCDEF";

int HexValue(char byte) noexcept {
  if (byte >= '0' && byte <= '9') {
    return byte - '0';
  }
  if (byte >= 'A' && byte <= 'F') {
    return byte - 'A' + 10;
  }
  if (byte >= 'a' && byte <= 'f') {
    return byte - 'a' + 10;
  }
  return -1;
}

// RFC 3986 section 2.3: ALPHA / DIGIT / "-" / "." / "_" / "~".
bool IsUnreserved(unsigned char byte) noexcept {
  return (byte >= 'A' && byte <= 'Z') || (byte >= 'a' && byte <= 'z') ||
         (byte >= '0' && byte <= '9') || byte == '-' || byte == '.' ||
         byte == '_' || byte == '~';
}

void AppendEscape(unsigned char byte, std::string* output) {
  output->push_back('%');
  output->push_back(kUpperHex[byte >> 4U]);
  output->push_back(kUpperHex[byte & 0x0FU]);
}

}  // namespace

std::string NormalizeRequestTarget(std::string_view request_target) {
  std::string normalized;
  normalized.reserve(request_target.size());
  // Output position of the latest malformed `%` kept as a raw byte. A decoded
  // byte can complete an escape with it (`%%37E` would become `%7E`), so once
  // the two bytes after it are hex digits it is written `%25` instead: no
  // decoded byte forms a new escape, and the result normalizes to itself.
  std::optional<std::size_t> kept_percent;
  const auto guard_kept_percent = [&normalized, &kept_percent]() {
    if (kept_percent.has_value() && *kept_percent + 3 == normalized.size() &&
        HexValue(normalized[*kept_percent + 1]) >= 0 &&
        HexValue(normalized[*kept_percent + 2]) >= 0) {
      normalized.insert(*kept_percent + 1, "25");
      kept_percent.reset();
    }
  };
  for (std::size_t index = 0; index < request_target.size(); ++index) {
    const unsigned char byte =
        static_cast<unsigned char>(request_target[index]);
    if (byte == '%' && index + 2 < request_target.size()) {
      const int high = HexValue(request_target[index + 1]);
      const int low = HexValue(request_target[index + 2]);
      if (high >= 0 && low >= 0) {
        const auto decoded = static_cast<unsigned char>(high * 16 + low);
        if (IsUnreserved(decoded)) {
          // `%7E` and `%62` match no rule written `%7E` or `%62`
          // (ydx-18-percent-equivalence).
          normalized.push_back(static_cast<char>(decoded));
          guard_kept_percent();
        } else {
          // `%3c` matches a rule written `%3C` but not one written `%3c`
          // (Y7; ydx-y7-*, ydx-18 `%2f`).
          AppendEscape(decoded, &normalized);
        }
        index += 2;
        continue;
      }
    }
    if (byte >= 0x80) {
      // A raw non-ASCII target byte matches the rule's upper-case escape and
      // never a raw rule byte (Y4; ydx-y4-*, ydx-20, ydx-21).
      AppendEscape(byte, &normalized);
      continue;
    }
    normalized.push_back(static_cast<char>(byte));
    if (byte == '%') {
      kept_percent = normalized.size() - 1;
    } else {
      guard_kept_percent();
    }
  }
  return normalized;
}

std::optional<UnmatchableRuleByte> FindUnmatchableRuleByte(
    std::string_view pattern) noexcept {
  for (std::size_t index = 0; index < pattern.size(); ++index) {
    const unsigned char byte = static_cast<unsigned char>(pattern[index]);
    if (byte >= 0x80) {
      return UnmatchableRuleByte{index, UnmatchableReason::raw_non_ascii};
    }
    if (byte != '%' || index + 2 >= pattern.size()) {
      continue;
    }
    const char high_digit = pattern[index + 1];
    const char low_digit = pattern[index + 2];
    const int high = HexValue(high_digit);
    const int low = HexValue(low_digit);
    if (high < 0 || low < 0) {
      continue;
    }
    // A normalized target holds a `%` before two hex digits only as an
    // escape it emitted: upper-case and never of an unreserved character.
    if (IsUnreserved(static_cast<unsigned char>(high * 16 + low))) {
      return UnmatchableRuleByte{index, UnmatchableReason::unreserved_escape};
    }
    if ((high_digit >= 'a' && high_digit <= 'f') ||
        (low_digit >= 'a' && low_digit <= 'f')) {
      return UnmatchableRuleByte{index, UnmatchableReason::lower_case_escape};
    }
    index += 2;
  }
  return std::nullopt;
}

bool AccessPatternMatches(std::string_view pattern,
                          std::string_view request_target) {
  if (pattern.empty()) {
    return false;
  }

  const bool anchored = pattern.back() == '$';
  if (anchored) {
    pattern.remove_suffix(1);
  }

  const std::size_t first_star = pattern.find('*');
  if (first_star == std::string_view::npos) {
    if (anchored) {
      return request_target == pattern;
    }
    return request_target.size() >= pattern.size() &&
           request_target.substr(0, pattern.size()) == pattern;
  }

  const bool leading_star = pattern.front() == '*';
  const bool trailing_star = pattern.back() == '*';
  std::vector<std::string_view> literals;
  for (std::size_t begin = 0; begin < pattern.size();) {
    const std::size_t star = pattern.find('*', begin);
    const std::size_t end =
        star == std::string_view::npos ? pattern.size() : star;
    if (end != begin) {
      literals.push_back(pattern.substr(begin, end - begin));
    }
    if (star == std::string_view::npos) {
      break;
    }
    begin = star + 1;
  }

  std::size_t first_literal = 0;
  std::size_t last_literal = literals.size();
  std::size_t cursor = 0;
  std::size_t limit = request_target.size();

  if (!leading_star) {
    const std::string_view prefix = literals[first_literal++];
    if (request_target.size() < prefix.size() ||
        request_target.substr(0, prefix.size()) != prefix) {
      return false;
    }
    cursor = prefix.size();
  }

  if (anchored && !trailing_star) {
    const std::string_view suffix = literals[--last_literal];
    if (request_target.size() < suffix.size()) {
      return false;
    }
    limit = request_target.size() - suffix.size();
    if (request_target.substr(limit) != suffix || cursor > limit) {
      return false;
    }
  }

  for (; first_literal < last_literal; ++first_literal) {
    const std::string_view literal = literals[first_literal];
    const std::optional<std::size_t> found =
        FindLiteral(request_target, literal, cursor, limit);
    if (!found) {
      return false;
    }
    cursor = *found + literal.size();
  }
  return true;
}

std::size_t AccessRuleSpecificity(std::string_view pattern) noexcept {
  const bool has_terminal_anchor = !pattern.empty() && pattern.back() == '$';
  std::size_t specificity = 0;
  for (std::size_t index = 0; index < pattern.size(); ++index) {
    if (pattern[index] == '*' ||
        (has_terminal_anchor && index + 1 == pattern.size())) {
      continue;
    }
    ++specificity;
  }
  return specificity;
}

MatchResult MatchAccessRules(const std::vector<AccessRuleView>& rules,
                             std::string_view request_target) {
  if (request_target.empty() || request_target.front() != '/') {
    return {true, DecisionSource::default_allow, std::nullopt};
  }
  const std::string normalized_target = NormalizeRequestTarget(request_target);

  std::optional<Candidate> winner;
  for (const AccessRuleView& rule : rules) {
    // An empty `Disallow:` allows everything. Standardized: RFC 9309 treats an
    // empty pattern as matching nothing to disallow; Yandex documents it as
    // equivalent to `Allow: /`. Modeled below as a matching, allowing candidate
    // with root specificity 1 and tagged so the decision stays traceable.
    const bool empty_disallow =
        rule.type == RuleType::disallow && rule.value.empty();
    if (rule.type == RuleType::allow && rule.value.empty()) {
      continue;
    }

    const bool matches =
        empty_disallow || AccessPatternMatches(rule.value, normalized_target);
    if (!matches) {
      continue;
    }

    const Candidate candidate{
        &rule,
        empty_disallow ? std::size_t{1}
                       : AccessRuleSpecificity(rule.value),
        rule.type == RuleType::allow || empty_disallow,
        empty_disallow,
    };
    if (!winner || IsBetter(candidate, *winner)) {
      winner = candidate;
    }
  }

  if (!winner) {
    return {true, DecisionSource::default_allow, std::nullopt};
  }

  const RuleMatch matched_rule{winner->rule->line, winner->rule->type,
                               std::string(winner->rule->value)};
  if (winner->effective_empty_disallow) {
    return {true, DecisionSource::effective_empty_disallow, matched_rule};
  }
  if (winner->allows) {
    return {true, DecisionSource::rule_allow, matched_rule};
  }
  return {false, DecisionSource::rule_disallow, matched_rule};
}

}  // namespace robotstxtyandex::detail
