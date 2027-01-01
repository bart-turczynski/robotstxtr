#ifndef ROBOTSTXTBING_SRC_ACCESS_GROUPING_H_
#define ROBOTSTXTBING_SRC_ACCESS_GROUPING_H_

#include <cstddef>
#include <optional>
#include <vector>

#include "directive_lexer.h"

namespace robotstxtbing::detail {

enum class AccessAttachment {
  grouped,
  orphan,
};

enum class AccessValueStatus {
  canonical,
  empty,
  missing_leading_slash,
};

struct AccessRecordReference {
  std::size_t record_index;
  std::optional<std::size_t> group_index;
  AccessAttachment attachment;
  AccessValueStatus value_status;
};

struct MetadataRecordReference {
  std::size_t record_index;

  // Sitemap records are global and always have no group. Crawl-delay records
  // refer to the access group open at their physical position, if any. The
  // indirection deliberately observes that group's final stacked agents.
  std::optional<std::size_t> group_index;
};

struct AccessGroup {
  std::size_t group_index;
  std::vector<std::size_t> agent_record_indices;
  std::vector<std::size_t> access_record_indices;
};

struct AccessGroupingIr {
  // Records remain in physical source order, and parse_to_ir gives none for a
  // blank or comment-only line, so a record's index says nothing about its line
  // (source.line does). All indices in this IR refer to
  // this vector, so repeated declarations and records remain distinct.
  std::vector<ClassifiedRecord> records;
  std::vector<AccessGroup> groups;
  std::vector<AccessRecordReference> access_records;
  std::vector<MetadataRecordReference> metadata_records;
  std::size_t classified_record_count;
};

// `bare_agent_ends_star_group` turns on spec 9.3 rule 3a: a
// `User-agent:` line with nothing after its colon ends a group whose names are
// all `*`, when it stands directly below an access record of that group that has
// a value. The access records below it are orphans until the next name. Without
// it, such a line has no effect.
AccessGroupingIr build_access_grouping_ir(
    std::vector<ClassifiedRecord> records,
    bool bare_agent_ends_star_group = false);

// What a named profile reads differently from the canonical records.
struct ProfileReadingRules {
  bool ObservedName::*accepted;     // the observed names it obeys (spec 9.2.4)
  bool bare_agent_ends_star_group;  // spec 9.3 rule 3a
};

inline constexpr ProfileReadingRules kBingbotReadingRules{
    &ObservedName::bingbot, true};
inline constexpr ProfileReadingRules kAdidxbotReadingRules{
    &ObservedName::adidxbot, false};

// The same body as one profile reads it (spec 9.2.4; BING-rmlmuqxr): every
// record whose observed name that profile accepts takes the directive it stands
// for, and the records are grouped again by the profile's rules. Nothing when
// the body holds no line the profile can read differently: `ir` is then its
// reading too.
std::optional<AccessGroupingIr> build_profile_ir(
    const AccessGroupingIr& ir, const ProfileReadingRules& rules);

}  // namespace robotstxtbing::detail

#endif  // ROBOTSTXTBING_SRC_ACCESS_GROUPING_H_
