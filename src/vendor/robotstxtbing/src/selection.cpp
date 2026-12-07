#include "selection.h"

#include <cstddef>
#include <string_view>
#include <utility>
#include <vector>

#include "directive_lexer.h"

namespace robotstxtbing::detail {
namespace {

// Fold a single byte A-Z -> a-z. ASCII only; leaves every other byte untouched.
// Deliberately NOT std::tolower/towlower (no locale, no wide characters).
char ascii_fold(char byte) noexcept {
  const unsigned char value = static_cast<unsigned char>(byte);
  if (value >= 'A' && value <= 'Z') {
    return static_cast<char>(value - 'A' + 'a');
  }
  return byte;
}

// ASCII case-insensitive byte-wise equality. Every non-letter byte must match
// exactly; letters match modulo A-Z<->a-z. No trimming or normalization here —
// the lexer already stripped OWS from the User-agent value.
bool ascii_equal_fold(std::string_view lhs, std::string_view rhs) noexcept {
  if (lhs.size() != rhs.size()) {
    return false;
  }
  for (std::size_t index = 0; index < lhs.size(); ++index) {
    if (ascii_fold(lhs[index]) != ascii_fold(rhs[index])) {
      return false;
    }
  }
  return true;
}

// A byte that may follow the token under the bingbot suffix boundary (spec §8
// amendment of 2026-12-05; BING-yhfmjkuj): `/`, SP or `*`, and nothing else
// (not HTAB, NUL, `-`, a letter, a digit or a non-ASCII byte).
bool is_suffix_boundary_byte(char byte) noexcept {
  return byte == '/' || byte == ' ' || byte == '*';
}

// Whether a User-agent value names the profile token: the whole value equals
// the token (ASCII case-fold), or, for a profile with the suffix boundary, the
// value starts with the token (ASCII case-fold) and the next byte is a
// boundary byte. Whatever follows that byte is not read.
bool value_names_token(std::string_view value,
                       const GroupSelectionProfile& profile) noexcept {
  if (ascii_equal_fold(value, profile.token)) {
    return true;
  }
  return profile.suffix_boundary && value.size() > profile.token.size() &&
         is_suffix_boundary_byte(value[profile.token.size()]) &&
         ascii_equal_fold(value.substr(0, profile.token.size()), profile.token);
}

// The User-agent records of `group` whose value names the profile token, in
// physical order. Non-empty iff the group names the token.
std::vector<std::size_t> agents_naming_token(
    const AccessGroupingIr& ir, const AccessGroup& group,
    const GroupSelectionProfile& profile) {
  std::vector<std::size_t> agents;
  for (const std::size_t agent_index : group.agent_record_indices) {
    if (value_names_token(ir.records[agent_index].value, profile)) {
      agents.push_back(agent_index);
    }
  }
  return agents;
}

// The User-agent records of `group` whose value is the literal `*`, in
// physical order. This is a case-sensitive byte compare (a wildcard token has no
// letters); a `*` group is exactly the OWS-trimmed User-agent value "*".
// Non-empty iff the group is a wildcard group.
std::vector<std::size_t> wildcard_agents(const AccessGroupingIr& ir,
                                         const AccessGroup& group) {
  std::vector<std::size_t> agents;
  for (const std::size_t agent_index : group.agent_record_indices) {
    if (ir.records[agent_index].value == std::string_view("*")) {
      agents.push_back(agent_index);
    }
  }
  return agents;
}

// Append a group's access record indices (already in document order) onto the
// running selection.
void append_group_access(const AccessGroup& group,
                         std::vector<std::size_t>& selection) {
  selection.insert(selection.end(), group.access_record_indices.begin(),
                   group.access_record_indices.end());
}

}  // namespace

GroupSelectionProfile bingbot_group_selection_profile() noexcept {
  return GroupSelectionProfile{/*token=*/"bingbot",
                               /*has_wildcard_fallback=*/true,
                               /*suffix_boundary=*/true};
}

GroupSelectionProfile adidxbot_group_selection_profile() noexcept {
  return GroupSelectionProfile{/*token=*/"adidxbot",
                               /*has_wildcard_fallback=*/false,
                               /*suffix_boundary=*/false};
}

GroupSelectionProfile generic_group_selection_profile(
    std::string_view token) noexcept {
  return GroupSelectionProfile{/*token=*/token,
                               /*has_wildcard_fallback=*/true,
                               /*suffix_boundary=*/false};
}

CandidateSelection select_candidate_group(const GroupSelectionProfile& profile,
                                          const AccessGroupingIr& ir) {
  CandidateSelection selection{{}, CandidateTier::none, {}};

  // (1) Exactly-named tier: union of every group naming the profile token, in
  // document order (repeated same-token groups merge). If any named group is
  // present -- even one with zero access records -- the `*` group is NOT
  // additionally applied.
  for (const AccessGroup& group : ir.groups) {
    std::vector<std::size_t> agents =
        agents_naming_token(ir, group, profile);
    if (!agents.empty()) {
      append_group_access(group, selection.records);
      selection.groups.push_back({group.group_index, std::move(agents)});
    }
  }
  if (!selection.groups.empty()) {
    selection.tier = CandidateTier::exact;
    return selection;
  }

  // (2) Wildcard fallback tier: only when the profile has a `*` fallback.
  if (profile.has_wildcard_fallback) {
    for (const AccessGroup& group : ir.groups) {
      std::vector<std::size_t> agents = wildcard_agents(ir, group);
      if (!agents.empty()) {
        append_group_access(group, selection.records);
        selection.groups.push_back({group.group_index, std::move(agents)});
      }
    }
    if (!selection.groups.empty()) {
      selection.tier = CandidateTier::wildcard;
    }
  }

  // (3) Otherwise empty => default-allow downstream (decided by U4/U6).
  return selection;
}

std::vector<std::size_t> select_candidate_access_records(
    const GroupSelectionProfile& profile, const AccessGroupingIr& ir) {
  return select_candidate_group(profile, ir).records;
}

}  // namespace robotstxtbing::detail
