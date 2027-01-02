#include "directive_lexer.h"

#include <cstddef>
#include <string_view>

namespace robotstxtbing::detail {
namespace {

struct ByteRange {
  std::size_t begin;
  std::size_t end;
};

constexpr bool is_ows(char byte) noexcept {
  return byte == ' ' || byte == '\t';
}

ByteRange trim_ows(std::string_view bytes, ByteRange range) noexcept {
  while (range.begin < range.end && is_ows(bytes[range.begin])) {
    ++range.begin;
  }
  while (range.end > range.begin && is_ows(bytes[range.end - 1])) {
    --range.end;
  }
  return range;
}

constexpr unsigned char ascii_lower(unsigned char byte) noexcept {
  if (byte >= static_cast<unsigned char>('A') &&
      byte <= static_cast<unsigned char>('Z')) {
    return static_cast<unsigned char>(byte + ('a' - 'A'));
  }
  return byte;
}

bool ascii_fold_equal(std::string_view actual,
                      std::string_view expected_lowercase) noexcept {
  if (actual.size() != expected_lowercase.size()) {
    return false;
  }
  for (std::size_t index = 0; index < actual.size(); ++index) {
    const auto byte = static_cast<unsigned char>(actual[index]);
    if (ascii_lower(byte) !=
        static_cast<unsigned char>(expected_lowercase[index])) {
      return false;
    }
  }
  return true;
}

DirectiveName classify_name(std::string_view name) noexcept {
  if (ascii_fold_equal(name, "user-agent")) {
    return DirectiveName::user_agent;
  }
  if (ascii_fold_equal(name, "allow")) {
    return DirectiveName::allow;
  }
  if (ascii_fold_equal(name, "disallow")) {
    return DirectiveName::disallow;
  }
  if (ascii_fold_equal(name, "sitemap")) {
    return DirectiveName::sitemap;
  }
  if (ascii_fold_equal(name, "crawl-delay")) {
    return DirectiveName::crawl_delay;
  }
  return DirectiveName::unknown;
}

struct ObservedNameEntry {
  std::string_view name;
  ObservedName meaning;
};

// Exact two-date spellings, on both profiles but for kAllowBingbot (spec
// §9.2.4).
constexpr ObservedName kDisallow{DirectiveName::disallow, true, true};
constexpr ObservedName kAllow{DirectiveName::allow, true, true};
constexpr ObservedName kAllowBingbot{DirectiveName::allow, true, false};
constexpr ObservedName kAgent{DirectiveName::user_agent, true, true};
constexpr ObservedNameEntry kObservedNames[] = {
    {"Disalow", kDisallow},
    {"disalow", kDisallow},
    {"DISALOW", kDisallow},
    {"Disallow-extra", kDisallow},
    {"disallow-extra", kDisallow},
    {"DISALLOW-EXTRA", kDisallow},
    {"Dissallow", kDisallow},
    {"dissallow", kDisallow},
    {"DISSALLOW", kDisallow},
    {"Dissalow", kDisallow},
    {"dissalow", kDisallow},
    {"DISSALOW", kDisallow},
    {"Diasllow", kDisallow},
    {"diasllow", kDisallow},
    {"DIASLLOW", kDisallow},
    {"Disallaw", kDisallow},
    {"disallaw", kDisallow},
    {"DISALLAW", kDisallow},
    {"Disallowed", kDisallow},
    {"disallowed", kDisallow},
    {"DISALLOWED", kDisallow},
    {"Disalowed", kDisallow},
    {"disalowed", kDisallow},
    {"DISALOWED", kDisallow},
    {"Disallawx", kDisallow},
    {"disallawx", kDisallow},
    {"DISALLAWX", kDisallow},
    {"Allowed", kAllow},
    {"allowed", kAllow},
    {"ALLOWED", kAllow},
    {"User agent", kAgent},
    {"user agent", kAgent},
    {"USER AGENT", kAgent},
    {"Useragent", kAgent},
    {"useragent", kAgent},
    {"USERAGENT", kAgent},
    {"DisallowAITraining", kDisallow},
    {"Disaloww", kDisallow},
    {"User-agents", kAgent},
    {"Allow\xC2\xBA", kAllow},
    {"AllowAITraining", kAllowBingbot},
};

constexpr ObservedName kNotObserved = {DirectiveName::none, false, false};

ObservedName find_observed_name(std::string_view name) noexcept {
  for (const ObservedNameEntry& entry : kObservedNames) {
    if (name == entry.name) {
      return entry.meaning;
    }
  }
  return kNotObserved;
}

// Keep the canonical missing-colon diagnostic and raw name. Only a
// profile copy splits the value from the line (build_profile_ir).
ObservedName colonless_name(std::string_view line) noexcept {
  if (line == "User-agent Other") {
    return kAgent;
  }
  for (const std::string_view prefix :
       {"Disallow /", "Disallow\t/", "Disallow   /", "Disalow /"}) {
    if (line.substr(0, prefix.size()) == prefix) {
      return kDisallow;
    }
  }
  return line.substr(0, 7) == "Allow /" ? kAllow : kNotObserved;
}

// The name of a line with a colon, outside the canonical five: an observed name
// itself, or an access line whose first colon stands inside its path, as in
// `Disallow /a:/b`. There the name begins with a name of an access rule, and a space
// or a slash follows it (spec 9.2.4, amendment of 2027-01-01).
ObservedName name_before_colon(std::string_view name) noexcept {
  const ObservedName whole = find_observed_name(name);
  const std::size_t end = name.find_first_of(" /");
  if (whole.directive != DirectiveName::none || end == std::string_view::npos) {
    return whole;
  }
  const std::string_view word = name.substr(0, end);
  switch (classify_name(word)) {
    case DirectiveName::disallow:
      return kDisallow;
    case DirectiveName::allow:
      return kAllow;
    default:
      break;
  }
  const ObservedName observed = find_observed_name(word);
  return observed.directive == DirectiveName::disallow ||
                 observed.directive == DirectiveName::allow
             ? observed
             : kNotObserved;
}

ByteSpan span_at(const PhysicalLine& line, ByteRange range) noexcept {
  return {line.position_at(range.begin), range.end - range.begin};
}

ClassifiedRecord base_record(PhysicalLine line, std::string_view syntax,
                             std::string_view comment) noexcept {
  const ByteSpan start = {line.position_at(0), 0};
  return {line,
          LexicalStatus::blank,
          DirectiveName::none,
          syntax,
          comment,
          {},
          {},
          start,
          start,
          start,
          kNotObserved};
}

}  // namespace

DirectiveName classify_directive_name(std::string_view name) noexcept {
  return classify_name(name);
}

bool is_blank_line(const PhysicalLine& line) noexcept {
  const std::size_t first = line.payload.find_first_not_of(" \t");
  return first == std::string_view::npos || line.payload[first] == '#';
}

ClassifiedRecord classify_directive(PhysicalLine line) noexcept {
  const std::size_t hash = line.payload.find('#');
  const std::size_t syntax_end =
      hash == std::string_view::npos ? line.payload.size() : hash;
  const std::string_view syntax = line.payload.substr(0, syntax_end);
  const std::string_view comment =
      hash == std::string_view::npos ? std::string_view{}
                                     : line.payload.substr(hash);
  ClassifiedRecord result = base_record(line, syntax, comment);

  const ByteRange logical = trim_ows(line.payload, {0, syntax_end});
  if (logical.begin == logical.end) {
    const ByteSpan blank_position = span_at(line, logical);
    result.name_span = blank_position;
    result.value_span = blank_position;
    result.diagnostic_span = blank_position;
    return result;
  }

  const std::size_t colon = line.payload.find(':', logical.begin);
  if (colon == std::string_view::npos || colon >= logical.end) {
    result.status = LexicalStatus::missing_colon;
    result.name = line.payload.substr(logical.begin,
                                      logical.end - logical.begin);
    result.observed = colonless_name(result.name);
    result.name_span = span_at(line, logical);
    result.value_span = span_at(line, {logical.end, logical.end});
    result.diagnostic_span = result.value_span;
    return result;
  }

  const ByteRange name_range =
      trim_ows(line.payload, {logical.begin, colon});
  const ByteRange value_range =
      trim_ows(line.payload, {colon + 1, logical.end});
  result.name = line.payload.substr(name_range.begin,
                                    name_range.end - name_range.begin);
  result.value = line.payload.substr(value_range.begin,
                                     value_range.end - value_range.begin);
  result.name_span = span_at(line, name_range);
  result.value_span = span_at(line, value_range);

  if (name_range.begin == name_range.end) {
    result.status = LexicalStatus::empty_name;
    result.diagnostic_span = result.name_span;
    return result;
  }

  for (std::size_t offset = name_range.begin; offset < name_range.end;
       ++offset) {
    if (static_cast<unsigned char>(line.payload[offset]) >= 0x80U) {
      result.observed = name_before_colon(result.name);
      result.status = LexicalStatus::non_ascii_name;
      result.diagnostic_span = span_at(line, {offset, offset + 1});
      return result;
    }
  }

  result.status = LexicalStatus::directive;
  result.directive = classify_name(result.name);
  if (result.directive == DirectiveName::unknown) {
    result.observed = name_before_colon(result.name);
  }
  result.diagnostic_span = result.name_span;
  return result;
}

}  // namespace robotstxtbing::detail
