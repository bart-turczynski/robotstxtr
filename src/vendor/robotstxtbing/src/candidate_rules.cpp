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

// Whether `lead trail` is the UTF-8 encoding of a member of the measured inert
// set (spec §10 amendment of 2026-12-03, BING-yhfmjkuj): U+0081, U+008D,
// U+008F, U+0090, U+009D; U+00A0-U+00FF; U+0301, U+0304, U+0305, U+0308,
// U+030A, U+0327. C2, C3 and CC are never UTF-8 continuation bytes, so a pair
// found anywhere in the value is exactly a well-formed encoding of a member;
// nothing is decoded.
bool is_inert_member_pair(unsigned char lead, unsigned char trail) noexcept {
  switch (lead) {
    case 0xC2:
      return trail == 0x81 || trail == 0x8D || trail == 0x8F ||
             trail == 0x90 || trail == 0x9D ||
             (trail >= 0xA0 && trail <= 0xBF);
    case 0xC3:
      return trail >= 0x80 && trail <= 0xBF;
    case 0xCC:
      return trail == 0x81 || trail == 0x84 || trail == 0x85 ||
             trail == 0x88 || trail == 0x8A || trail == 0xA7;
    default:
      return false;
  }
}

bool contains_inert_member(std::string_view value) noexcept {
  for (std::size_t i = 0; i + 1 < value.size(); ++i) {
    if (is_inert_member_pair(static_cast<unsigned char>(value[i]),
                             static_cast<unsigned char>(value[i + 1]))) {
      return true;
    }
  }
  return false;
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
    const std::vector<std::size_t>& selected_record_indices) {
  std::vector<MatchableRule> rules;
  rules.reserve(selected_record_indices.size());
  for (const std::size_t record_index : selected_record_indices) {
    const ClassifiedRecord& record = ir.records[record_index];
    if (is_inert_access_record(record)) {
      continue;  // inert => contributes no candidate rule.
    }
    rules.push_back(MatchableRule{rule_type_of(record.directive), record.value,
                                  record.source.line});
  }
  return rules;
}

}  // namespace robotstxtbing::detail
