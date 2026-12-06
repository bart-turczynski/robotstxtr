#include "physical_scanner.h"

#include <cstddef>
#include <string_view>
#include <utility>
#include <vector>

#include "robotstxtbing/limits.h"

namespace robotstxtbing::detail {

ScanResult scan_physical_lines(std::string_view body) {
  if (body.size() > kMaxBodyBytes) {
    return {ScanStatus::body_limit_exceeded, {}, {1, 1, 0}};
  }

  std::vector<PhysicalLine> lines;
  std::size_t line_start = 0;
  std::size_t line_number = 1;

  // Spec 9.1 (amended 2026-12-03, BING-yhfmjkuj): a lone CR, a lone LF and a
  // CR LF pair each end a line, so CR CR LF is two line ends.
  while (line_start < body.size()) {
    const std::size_t terminator = body.find_first_of("\r\n", line_start);
    const bool terminated = terminator != std::string_view::npos;
    const std::size_t payload_end = terminated ? terminator : body.size();

    const std::size_t payload_size = payload_end - line_start;
    if (payload_size > kMaxPhysicalLineBytes) {
      return {ScanStatus::line_length_limit_exceeded,
              std::move(lines),
              {line_number, kMaxPhysicalLineBytes + 1,
               line_start + kMaxPhysicalLineBytes}};
    }

    lines.push_back(
        {body.substr(line_start, payload_size), line_number, line_start});

    if (!terminated) {
      break;
    }
    line_start = terminator + 1;
    if (body[terminator] == '\r' && line_start < body.size() &&
        body[line_start] == '\n') {
      ++line_start;
    }
    ++line_number;
  }

  return {ScanStatus::scanned, std::move(lines), {0, 0, 0}};
}

}  // namespace robotstxtbing::detail
