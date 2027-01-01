#include "parser.h"

#include <cstddef>
#include <cstdint>
#include <limits>
#include <optional>
#include <string_view>
#include <utility>
#include <vector>

#include "access_grouping.h"
#include "crawl_delay_value.h"
#include "directive_lexer.h"
#include "physical_scanner.h"
#include "robotstxtbing/limits.h"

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

// Whether the record uses up one access rule of the limit. An observed
// form of an access rule counts whichever profile accepts it, so no
// profile's reading of the body can exceed the limit (BING-rmlmuqxr).
bool counts_as_access_rule(const ClassifiedRecord& record) noexcept {
  return is_access_record(record) ||
         record.observed.directive == DirectiveName::allow ||
         record.observed.directive == DirectiveName::disallow;
}

// The number of records parse_to_ir makes of the body, so that it takes their
// memory once. A blank or comment-only line has no part in a reading and leaves
// none: a record is about 200 bytes, and an empty line is one.
// Every record carries its own line number.
std::size_t count_records(std::string_view body) noexcept {
  PhysicalLineReader lines(body);
  std::size_t count = 0;
  while (count < kMaxClassifiedRecords) {
    const std::optional<PhysicalLine> line = lines.next();
    if (!line.has_value()) {
      break;
    }
    if (!is_blank_line(*line)) {
      ++count;
    }
  }
  return count;
}

ByteSpan zero_length_span(BytePosition position) noexcept {
  return {position, 0};
}

void add_seed(std::vector<DiagnosticSeed>& diagnostics,
              DiagnosticSeedCode code, ByteSpan span) {
  diagnostics.push_back({code, span});
}

void add_crawl_delay_seed(const ClassifiedRecord& record,
                          std::vector<DiagnosticSeed>& diagnostics) {
  switch (classify_crawl_delay_value(record.value).status) {
    case robotstxtbing::CrawlDelayValueStatus::empty:
      add_seed(diagnostics, DiagnosticSeedCode::empty_crawl_delay,
               record.value_span);
      return;
    case robotstxtbing::CrawlDelayValueStatus::invalid:
      add_seed(diagnostics, DiagnosticSeedCode::invalid_crawl_delay,
               record.value_span);
      return;
    case robotstxtbing::CrawlDelayValueStatus::overflow:
      add_seed(diagnostics, DiagnosticSeedCode::crawl_delay_overflow,
               record.value_span);
      return;
    case robotstxtbing::CrawlDelayValueStatus::parsed:
      return;
  }
}

void add_record_seeds(const ClassifiedRecord& record, bool has_open_group,
                      std::vector<DiagnosticSeed>& diagnostics) {
  switch (record.status) {
    case LexicalStatus::blank:
      return;
    case LexicalStatus::missing_colon:
      add_seed(diagnostics, DiagnosticSeedCode::missing_colon,
               record.diagnostic_span);
      return;
    case LexicalStatus::empty_name:
      add_seed(diagnostics, DiagnosticSeedCode::empty_field_name,
               record.diagnostic_span);
      return;
    case LexicalStatus::non_ascii_name:
      add_seed(diagnostics, DiagnosticSeedCode::non_ascii_field_name,
               record.diagnostic_span);
      return;
    case LexicalStatus::directive:
      break;
  }

  switch (record.directive) {
    case DirectiveName::none:
      return;
    case DirectiveName::unknown:
      add_seed(diagnostics, DiagnosticSeedCode::unknown_directive,
               record.name_span);
      return;
    case DirectiveName::user_agent:
      if (record.value.empty()) {
        add_seed(diagnostics, DiagnosticSeedCode::empty_user_agent,
                 record.value_span);
      }
      return;
    case DirectiveName::allow:
    case DirectiveName::disallow:
      if (!has_open_group) {
        add_seed(diagnostics, DiagnosticSeedCode::orphan_access_rule,
                 record.name_span);
      }
      if (record.value.empty()) {
        add_seed(diagnostics, DiagnosticSeedCode::empty_access_rule,
                 record.value_span);
      } else if (record.value.front() != '/') {
        add_seed(diagnostics,
                 DiagnosticSeedCode::access_value_missing_slash,
                 record.value_span);
      }
      return;
    case DirectiveName::sitemap:
      if (record.value.empty()) {
        add_seed(diagnostics, DiagnosticSeedCode::empty_sitemap,
                 record.value_span);
      }
      return;
    case DirectiveName::crawl_delay:
      add_crawl_delay_seed(record, diagnostics);
      return;
  }
}

ParserResult limit_failure(ParserStatus status,
                           DiagnosticSeedCode diagnostic_code,
                           ByteSpan diagnostic_span,
                           std::vector<DiagnosticSeed> diagnostics) {
  diagnostics.push_back({diagnostic_code, diagnostic_span});
  return {status, std::nullopt, std::move(diagnostics)};
}

}  // namespace

ParserResult parse_to_ir(std::string_view body) {
  PhysicalLineReader lines(body);
  if (lines.status() == ScanStatus::body_limit_exceeded) {
    return limit_failure(
        ParserStatus::body_limit_exceeded,
        DiagnosticSeedCode::body_limit_exceeded,
        zero_length_span(lines.limit_position()), {});
  }

  std::vector<ClassifiedRecord> records;
  records.reserve(count_records(body));
  std::vector<DiagnosticSeed> diagnostics;
  // Whether a User-agent line with a value came before. The diagnostics follow the
  // canonical reading, in which nothing closes a group, so the first such line
  // decides which access rules are orphans. Bingbot's own reading can have more
  // orphans (spec §9.3 rule 3a, build_profile_ir).
  bool has_open_group = false;
  std::size_t access_rule_count = 0;

  while (const std::optional<PhysicalLine> line = lines.next()) {
    if (is_blank_line(*line)) {
      continue;
    }
    const ClassifiedRecord record = classify_directive(*line);
    const bool counts_as_rule = counts_as_access_rule(record);

    if (records.size() == kMaxClassifiedRecords) {
      return limit_failure(ParserStatus::record_limit_exceeded,
                           DiagnosticSeedCode::record_limit_exceeded,
                           record.name_span, std::move(diagnostics));
    }
    if (counts_as_rule && access_rule_count == kMaxAccessRules) {
      return limit_failure(ParserStatus::rule_limit_exceeded,
                           DiagnosticSeedCode::rule_limit_exceeded,
                           record.name_span, std::move(diagnostics));
    }

    add_record_seeds(record, has_open_group, diagnostics);
    if (is_recognized(record, DirectiveName::user_agent) &&
        !record.value.empty()) {
      has_open_group = true;
    }
    records.push_back(record);
    if (counts_as_rule) {
      ++access_rule_count;
    }
  }

  if (lines.status() == ScanStatus::line_length_limit_exceeded) {
    return limit_failure(
        ParserStatus::line_length_limit_exceeded,
        DiagnosticSeedCode::line_length_limit_exceeded,
        zero_length_span(lines.limit_position()), std::move(diagnostics));
  }

  return {ParserStatus::parsed,
          build_access_grouping_ir(std::move(records)),
          std::move(diagnostics)};
}

}  // namespace robotstxtbing::detail
