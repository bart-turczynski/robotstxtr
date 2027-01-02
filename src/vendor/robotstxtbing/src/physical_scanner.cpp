#include "physical_scanner.h"

#include <cstddef>
#include <optional>
#include <string_view>
#include <utility>
#include <vector>

#include "robotstxtbing/limits.h"

namespace robotstxtbing::detail {

PhysicalLineReader::PhysicalLineReader(std::string_view body) noexcept
    : body_(body) {
  if (body.size() > kMaxBodyBytes) {
    stop_at_limit(ScanStatus::body_limit_exceeded, {1, 1, 0});
  }
}

void PhysicalLineReader::stop_at_limit(ScanStatus status,
                                       BytePosition position) noexcept {
  status_ = status;
  limit_position_ = position;
  line_start_ = body_.size();
}

// Spec 9.1 (amended 2026-12-03, BING-yhfmjkuj): a lone CR, a lone LF and a
// CR LF pair each end a line, so CR CR LF is two line ends.
std::optional<PhysicalLine> PhysicalLineReader::next() noexcept {
  if (line_start_ >= body_.size()) {
    return std::nullopt;
  }
  const std::size_t terminator = body_.find_first_of("\r\n", line_start_);
  const bool terminated = terminator != std::string_view::npos;
  const std::size_t payload_end = terminated ? terminator : body_.size();

  const std::size_t payload_size = payload_end - line_start_;
  if (payload_size > kMaxPhysicalLineBytes) {
    stop_at_limit(ScanStatus::line_length_limit_exceeded,
                  {line_number_, kMaxPhysicalLineBytes + 1,
                   line_start_ + kMaxPhysicalLineBytes});
    return std::nullopt;
  }

  const PhysicalLine line{body_.substr(line_start_, payload_size), line_number_,
                          line_start_};
  if (!terminated) {
    line_start_ = body_.size();
    return line;
  }
  line_start_ = terminator + 1;
  if (body_[terminator] == '\r' && line_start_ < body_.size() &&
      body_[line_start_] == '\n') {
    ++line_start_;
  }
  ++line_number_;
  return line;
}

ScanResult scan_physical_lines(std::string_view body) {
  PhysicalLineReader reader(body);
  std::vector<PhysicalLine> lines;
  while (const std::optional<PhysicalLine> line = reader.next()) {
    lines.push_back(*line);
  }
  return {reader.status(), std::move(lines), reader.limit_position()};
}

}  // namespace robotstxtbing::detail
