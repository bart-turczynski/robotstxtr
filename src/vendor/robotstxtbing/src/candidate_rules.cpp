#include "candidate_rules.h"

#include <cstddef>
#include <string_view>
#include <vector>

#include "directive_lexer.h"
#include "robotstxtbing/result.h"

namespace robotstxtbing::detail {
namespace {

// Map a recognized access directive to its public RuleType. Selected records are
// always allow/disallow access records (U1 selects only access records of
// selected groups), so no other directive reaches here.
RuleType rule_type_of(DirectiveName directive) noexcept {
  return directive == DirectiveName::allow ? RuleType::allow
                                           : RuleType::disallow;
}

// Whether `rest` starts with the UTF-8 encoding of a member of the measured
// inert set (spec §10 amendment of 2026-12-03, BING-yhfmjkuj): U+0081, U+008D,
// U+008F, U+0090, U+009D; U+00A0-U+00FF; U+0301, U+0304, U+0305, U+0308,
// U+030A, U+0327; and, by the amendment of 2026-12-26, U+0110, U+2019 and
// U+20AC. C2, C3, C4, CC and E2 are never UTF-8 continuation bytes, so a
// sequence found anywhere in the value is exactly a well-formed encoding of a
// member; nothing is decoded.
bool starts_with_inert_member(std::string_view rest) noexcept {
  if (rest.size() < 2) {
    return false;
  }
  const auto trail = static_cast<unsigned char>(rest[1]);
  switch (static_cast<unsigned char>(rest[0])) {
    case 0xC2:
      return trail == 0x81 || trail == 0x8D || trail == 0x8F ||
             trail == 0x90 || trail == 0x9D ||
             (trail >= 0xA0 && trail <= 0xBF);
    case 0xC3:
      return trail >= 0x80 && trail <= 0xBF;
    case 0xC4:
      return trail == 0x90;
    case 0xCC:
      return trail == 0x81 || trail == 0x84 || trail == 0x85 ||
             trail == 0x88 || trail == 0x8A || trail == 0xA7;
    case 0xE2: {
      const std::string_view member = rest.substr(0, 3);
      return member == "\xE2\x80\x99" || member == "\xE2\x82\xAC";
    }
    default:
      return false;
  }
}

bool contains_inert_member(std::string_view value) noexcept {
  for (std::size_t i = 0; i < value.size(); ++i) {
    if (starts_with_inert_member(value.substr(i))) {
      return true;
    }
  }
  return false;
}

// The length of the directory an index Allow opens, its last slash included, or 0
// when `value` is no index value. Bytes as written: no case folding, no decoding,
// and a `?` or `*` before the slash is a byte like any other.
std::size_t index_directory_bytes(std::string_view value) noexcept {
  constexpr std::string_view kIndex = "/index.htm";
  const std::size_t slash = value.rfind('/');
  if (slash == std::string_view::npos ||
      value.substr(slash, kIndex.size()) != kIndex) {
    return 0;
  }
  return slash + 1;
}

}  // namespace

bool is_inert_access_record(const ClassifiedRecord& record) noexcept {
  // An empty value is inert, and so is a value that contains, anywhere, the
  // UTF-8 encoding of a member of the measured inert set. Byte-transparent: no
  // decoding, normalization or trim (the lexer already trimmed OWS). Malformed
  // UTF-8 is ordinary bytes. A missing-leading-slash or canonical value is a
  // real matchable rule.
  return record.value.empty() || contains_inert_member(record.value);
}

std::vector<MatchableRule> build_matchable_rules(
    const AccessGroupingIr& ir,
    const std::vector<std::size_t>& selected_record_indices,
    IndexAllow index_allow) {
  std::vector<MatchableRule> rules;
  rules.reserve(selected_record_indices.size());
  for (const std::size_t record_index : selected_record_indices) {
    const ClassifiedRecord& record = ir.records[record_index];
    if (is_inert_access_record(record)) {
      continue;  // inert => contributes no candidate rule.
    }
    const RuleType type = rule_type_of(record.directive);
    const bool opens_directory = index_allow == IndexAllow::opens_directory &&
                                 type == RuleType::allow;
    rules.push_back(MatchableRule{
        type, record.value, record.source.line,
        opens_directory ? index_directory_bytes(record.value) : 0});
  }
  return rules;
}

}  // namespace robotstxtbing::detail
