#include "access_grouping.h"

#include <algorithm>
#include <cstddef>
#include <optional>
#include <string_view>
#include <utility>
#include <vector>

namespace robotstxtbing::detail {
namespace {

bool is_recognized(const ClassifiedRecord& record,
                   DirectiveName directive) noexcept {
  return record.status == LexicalStatus::directive &&
         record.directive == directive;
}

bool is_access_record(const ClassifiedRecord& record) noexcept {
  return is_recognized(record, DirectiveName::allow) ||
         is_recognized(record, DirectiveName::disallow);
}

// §9.3 rule 2a (BING-kjkthrqi, owner ruling 2026-12-03): a colon-less line
// whose first OWS-delimited token is not a recognized directive name. The
// token ends at the first OWS byte (space or tab, §9.2) only, so
// `Disallow/x` and `Disallow\v/x` have unrecognized first tokens. The test
// uses the lexer's own recognized-key table (ASCII case-folded, whole
// token), so `Disallow /x` or `crawl-delay 5` is not one; `Foobar baz` is,
// and so is a token led by a non-ASCII byte or a BOM.
bool is_colon_less_unrecognized(const ClassifiedRecord& record) noexcept {
  if (record.status != LexicalStatus::missing_colon) {
    return false;
  }
  const std::string_view name = record.name;
  std::size_t token_end = 0;
  while (token_end < name.size() && name[token_end] != ' ' &&
         name[token_end] != '\t') {
    ++token_end;
  }
  return classify_directive_name(name.substr(0, token_end)) ==
         DirectiveName::unknown;
}

AccessValueStatus access_value_status(
    const ClassifiedRecord& record) noexcept {
  if (record.value.empty()) {
    return AccessValueStatus::empty;
  }
  if (record.value.front() != '/') {
    return AccessValueStatus::missing_leading_slash;
  }
  return AccessValueStatus::canonical;
}

}  // namespace

AccessGroupingIr build_access_grouping_ir(
    std::vector<ClassifiedRecord> records) {
  AccessGroupingIr result{std::move(records), {}, {}, {}, 0};
  std::optional<std::size_t> open_group;
  bool open_group_has_access = false;
  // §9.3 rule 2a: a recognized Sitemap or Crawl-delay record, an unknown
  // field, or a colon-less line whose first token is not a recognized
  // directive name, appearing between stacked User-agent records (after a
  // User-agent, before this group's first retained access record) ends the
  // stacked run. The next recognized User-agent then starts a new group.
  bool stacked_run_sealed = false;

  for (std::size_t record_index = 0; record_index < result.records.size();
       ++record_index) {
    const ClassifiedRecord& record = result.records[record_index];
    if (record.status != LexicalStatus::blank) {
      ++result.classified_record_count;
    }

    if (is_recognized(record, DirectiveName::user_agent)) {
      if (record.value.empty()) {
        continue;
      }

      if (!open_group.has_value() || open_group_has_access ||
          stacked_run_sealed) {
        const std::size_t group_index = result.groups.size();
        result.groups.push_back({group_index, {}, {}});
        open_group = group_index;
        open_group_has_access = false;
        stacked_run_sealed = false;
      }
      result.groups[*open_group].agent_record_indices.push_back(record_index);
      continue;
    }

    if (is_access_record(record)) {
      const AccessAttachment attachment = open_group.has_value()
                                                ? AccessAttachment::grouped
                                                : AccessAttachment::orphan;
      result.access_records.push_back(
          {record_index, open_group, attachment, access_value_status(record)});
      if (open_group.has_value()) {
        result.groups[*open_group].access_record_indices.push_back(record_index);
        open_group_has_access = true;
      }
      continue;
    }

    // §9.3 rule 2a: a recognized Sitemap or Crawl-delay record, an unknown
    // field, or a colon-less line led by an unrecognized name seals an open
    // stacked User-agent run that has not yet retained an access record.
    // Blank and comment records, empty-name and non-ASCII-name `Name: value`
    // lines, and a colon-less line led by a recognized name never seal; a
    // colon-less line led by a non-ASCII token or a BOM does seal.
    const bool seals_stacked_run =
        open_group.has_value() && !open_group_has_access;

    if (is_recognized(record, DirectiveName::sitemap)) {
      result.metadata_records.push_back({record_index, std::nullopt});
      if (seals_stacked_run) {
        stacked_run_sealed = true;
      }
      continue;
    }

    if (is_recognized(record, DirectiveName::crawl_delay)) {
      // The Crawl-delay group_agents (§11.2) are snapshotted here: it references
      // the group open at this line, which holds exactly the preceding stacked
      // agents it terminates when it seals the run.
      result.metadata_records.push_back({record_index, open_group});
      if (seals_stacked_run) {
        stacked_run_sealed = true;
      }
      continue;
    }

    if (is_recognized(record, DirectiveName::unknown) ||
        is_colon_less_unrecognized(record)) {
      if (seals_stacked_run) {
        stacked_run_sealed = true;
      }
    }
  }

  return result;
}

std::optional<AccessGroupingIr> build_profile_ir(
    const AccessGroupingIr& ir, bool ObservedName::*accepted) {
  if (std::none_of(ir.records.begin(), ir.records.end(),
                   [accepted](const ClassifiedRecord& record) {
                     return record.observed.*accepted;
                   })) {
    return std::nullopt;
  }
  std::vector<ClassifiedRecord> records = ir.records;
  for (ClassifiedRecord& record : records) {
    if (record.observed.*accepted) {
      if (record.status == LexicalStatus::missing_colon) {
        const auto end = record.name.find_first_of(" \t");
        const auto start = record.name.find_first_not_of(" \t", end);
        record.value = record.name.substr(start);
        record.name = record.name.substr(0, end);
        record.name_span.byte_length = end;
        record.value_span = {record.source.position_at(
                                 record.name_span.begin.byte_column - 1 + start),
                             record.value.size()};
      }
      record.status = LexicalStatus::directive;
      record.directive = record.observed.directive;
    }
  }
  return build_access_grouping_ir(std::move(records));
}

}  // namespace robotstxtbing::detail
