#ifndef ROBOTSTXTBING_SRC_SELECTION_H_
#define ROBOTSTXTBING_SRC_SELECTION_H_

#include <cstddef>
#include <string_view>
#include <vector>

#include "access_grouping.h"

namespace robotstxtbing::detail {

// §8 profile group-selection tables (BING-oskjaapn, IMPL U1).
//
// This unit encodes the TWO frozen §8 ordered group-selection tables, plus the
// generic token profile (BING-qbleilcu, declared below), that decide which
// retained access records are CANDIDATES for a profile. It consumes the
// AccessGroupingIr the parser already produced (group boundaries, including the
// §9.3 rule 2a seals from U0, are NOT recomputed here) and returns the SELECTED
// CANDIDATE RULE SET: the access records of the selected group(s). There is NO
// matching here — the winner decision (U4) and Policy::Evaluate (U6) are later.
//
// All three profiles (the two frozen ones and the generic one) share one
// selection ALGORITHM modulo two settings: the `*` fallback, and the bytes that
// may follow the name in a User-agent value (spec §8 amendments of 2026-12-05
// and 2026-12-26).
// There is no "most specific token", no longest-match, no cross-profile
// fallback. Token comparison is ASCII case-insensitive (A-Z<->a-z on bytes
// only; never locale-aware). A `*` group is the literal User-agent value `*`.

// One profile's frozen §8 selection configuration.
struct GroupSelectionProfile {
  // The profile's exact product token, matched ASCII case-insensitively against a
  // group's User-agent values. Byte-transparent otherwise (no normalization).
  std::string_view token;

  // Whether a `User-agent: *` group is a fallback when no exactly-named group
  // matches. Bingbot: true. AdIdxBot: false (no `*` fallback whatsoever).
  bool has_wildcard_fallback;

  // The boundary bytes: a value also names the token when it starts with the
  // token (ASCII case-folded) and the next byte is one of these, whatever
  // follows. Empty: only the whole value names the token.
  //   * a dot and the ASCII digits (`bingbot2`, `adidxbot.x`): Bingbot and
  //     AdIdxBot (owner ruling 2026-12-26). `2` and `.x` are tester_observed on
  //     both; the other digits, other bytes after either, a bare dot and the case
  //     folding are inferred.
  //   * `/`, SP and `*` (`bingbot/2.0`, `bingbot 2.0`, `bingbot*`,
  //     `bingbot/`): Bingbot only (B2, owner ruling 2026-12-05). The first three
  //     spellings are tester_observed, the generalization and its case folding
  //     inferred. No Tester cell has put one of them after `adidxbot`.
  //   * the generic mode: none.
  std::string_view boundary_bytes;
};

// The two frozen profile configurations. U6 owns product_token -> profile
// resolution (and the unsupported_profile decision); these are exposed so it can
// pick. Bingbot has a `*` fallback; AdIdxBot does not.
// Since 2026-11-29 (maintainer decision A, 2026-11-28; BING-qbleilcu)
// Policy::EvaluateToken also resolves every other RFC 9309 product token, to the
// generic profile below; Policy::Evaluate still resolves only these two.
GroupSelectionProfile bingbot_group_selection_profile() noexcept;
GroupSelectionProfile adidxbot_group_selection_profile() noexcept;

// The generic token mode (BING-qbleilcu): project_behavior, not Bing evidence.
// The caller's token with a `*` fallback, i.e. exact_else_wildcard: the token's
// own group(s), compared on the whole value ASCII case-insensitively, else the
// `*` group(s), else none. No prefix, suffix, version or alias tolerance, and no
// family tier: it MUST NOT share the boundary bytes of the two named profiles or
// any later widening of theirs. The returned
// view aliases `token`, so the profile lives only as long as the caller's token.
GroupSelectionProfile generic_group_selection_profile(
    std::string_view token) noexcept;

// Which tier of the selection algorithm decided (BING-qbleilcu).
enum class CandidateTier {
  exact,     // (1) at least one group names the token, even with zero rules
  wildcard,  // (2) no named group; the fallback found at least one `*` group
  none,      // (3) nothing selected: default allow downstream
};

// One group the selection used: its index into `ir.groups`, and the indices
// (into `ir.records`) of the User-agent records that qualified it at the
// deciding tier (the token's records for `exact`, the `*` records for
// `wildcard`), in physical order.
struct CandidateGroup {
  std::size_t group_index;
  std::vector<std::size_t> qualifying_agent_record_indices;
};

// The full selection: the candidate access records exactly as
// select_candidate_access_records returns them, the deciding tier, and the
// groups that contributed, in physical order (merged groups and groups with zero
// access records included). `groups` is empty iff `tier` is `none`.
struct CandidateSelection {
  std::vector<std::size_t> records;
  CandidateTier tier;
  std::vector<CandidateGroup> groups;
};

CandidateSelection select_candidate_group(const GroupSelectionProfile& profile,
                                          const AccessGroupingIr& ir);

// The selected candidate rule set for a profile: record indices (into
// `ir.records`) of the access records of the selected group(s), in document
// order.
//
// Algorithm (frozen §8, verbatim from the accepted selection expectations,
// except the parenthesized `boundary_bytes` clause in (1): that is the
// amendments of 2026-12-05 (B2) and 2026-12-26, whose observed spellings are
// tester_observed and whose generalizations are inferred, not part of the
// frozen text):
//   (1) Collect every group whose agent tokens contain a case-insensitive exact
//       match to the profile token (for a profile with `boundary_bytes`, also
//       the token followed by one of them and anything after it). If any, the
//       selection is the union of those groups' access records (repeated
//       same-token groups merge in document order; the `*` group is NOT
//       additionally applied).
//   (2) Else, if the profile has a wildcard fallback, the selection is the union
//       of the `*` group(s)' access records.
//   (3) Else the selection is empty.
//
// An EMPTY selection means default-allow downstream; U1 returns the empty set and
// does NOT decide default-allow (that is U4/U6). Orphan access records belong to
// no group and are never selected here.
//
// Equal to select_candidate_group(profile, ir).records (BING-qbleilcu).
std::vector<std::size_t> select_candidate_access_records(
    const GroupSelectionProfile& profile, const AccessGroupingIr& ir);

}  // namespace robotstxtbing::detail

#endif  // ROBOTSTXTBING_SRC_SELECTION_H_
