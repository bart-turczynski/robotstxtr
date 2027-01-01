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

// §9.3 rule 2a, the colon-less case (BING-kjkthrqi, 2026-12-03; as amended on
// 2026-12-25). True for a line without a colon that has at least
// two OWS-delimited tokens (space or tab, §9.2) and whose first token is
// `Crawl-delay` or no directive name: `Foobar baz`, `Crawl-delay 5`. The name
// test is the lexer's own recognized-key table (ASCII case-folded, whole
// token). A line of one token is never one, whatever the token: `Foobar`,
// `Disallow/x`. Nor is a line led by another directive name, `Disallow x`.
bool is_colon_less_run_end(const ClassifiedRecord& record) noexcept {
  if (record.status != LexicalStatus::missing_colon) {
    return false;
  }
  // The lexer trims OWS and the comment, so OWS inside `name` means that a
  // second token follows.
  const std::size_t token_end = record.name.find_first_of(" \t");
  if (token_end == std::string_view::npos) {
    return false;
  }
  const DirectiveName first =
      classify_directive_name(record.name.substr(0, token_end));
  return first == DirectiveName::unknown || first == DirectiveName::crawl_delay;
}

// A `User-agent` line with nothing at all after its colon, not even a space or
// a comment: the one form of an empty name the Tester was asked about
// (spec 9.3 rule 3a). The field name is a canonical one, in any capitalization.
bool is_bare_user_agent(const ClassifiedRecord& record) noexcept {
  return is_recognized(record, DirectiveName::user_agent) &&
         record.observed.directive == DirectiveName::none &&
         record.comment.empty() && record.syntax.back() == ':' &&
         record.value.empty();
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
    std::vector<ClassifiedRecord> records, bool bare_agent_ends_star_group) {
  AccessGroupingIr result{std::move(records), {}, {}, {}, 0};
  std::optional<std::size_t> open_group;
  bool open_group_has_access = false;
  bool open_group_names_only_star = false;
  // Whether the last record is a rule of the open group and has a value. Blank
  // and comment-only lines don't count (rule 5).
  bool below_rule = false;
  // §9.3 rule 2a: a recognized Sitemap or Crawl-delay record, an unknown
  // field, or a colon-less line that is_colon_less_run_end() accepts,
  // appearing between stacked User-agent records (after a User-agent, before
  // this group's first retained access record) ends the stacked run. The next
  // recognized User-agent then starts a new group.
  bool stacked_run_sealed = false;

  for (std::size_t record_index = 0; record_index < result.records.size();
       ++record_index) {
    const ClassifiedRecord& record = result.records[record_index];
    if (record.status == LexicalStatus::blank) {
      continue;
    }
    ++result.classified_record_count;
    const bool directly_below_rule = below_rule;
    below_rule = false;

    if (is_recognized(record, DirectiveName::user_agent)) {
      if (record.value.empty()) {
        // §9.3 rule 3a.
        if (bare_agent_ends_star_group && directly_below_rule &&
            open_group_names_only_star && is_bare_user_agent(record)) {
          open_group.reset();
          open_group_has_access = false;
        }
        continue;
      }

      if (!open_group.has_value() || open_group_has_access ||
          stacked_run_sealed) {
        const std::size_t group_index = result.groups.size();
        result.groups.push_back({group_index, {}, {}});
        open_group = group_index;
        open_group_has_access = false;
        open_group_names_only_star = true;
        stacked_run_sealed = false;
      }
      open_group_names_only_star =
          open_group_names_only_star && record.value == "*";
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
        below_rule = !record.value.empty();
      }
      continue;
    }

    // §9.3 rule 2a: these records seal an open stacked User-agent run that has
    // not yet retained an access record. Blank and comment records, empty-name
    // and non-ASCII-name `Name: value` lines, and every other colon-less line
    // never seal.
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
        is_colon_less_run_end(record)) {
      if (seals_stacked_run) {
        stacked_run_sealed = true;
      }
    }
  }

  return result;
}

std::optional<AccessGroupingIr> build_profile_ir(
    const AccessGroupingIr& ir, const ProfileReadingRules& rules) {
  if (std::none_of(ir.records.begin(), ir.records.end(),
                   [&rules](const ClassifiedRecord& record) {
                     return record.observed.*rules.accepted ||
                            (rules.bare_agent_ends_star_group &&
                             is_bare_user_agent(record));
                   })) {
    return std::nullopt;
  }
  std::vector<ClassifiedRecord> records = ir.records;
  for (ClassifiedRecord& record : records) {
    if (record.observed.*rules.accepted) {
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
  return build_access_grouping_ir(std::move(records),
                                  rules.bare_agent_ends_star_group);
}

}  // namespace robotstxtbing::detail
