#ifndef ROBOTSTXTBING_SRC_PHYSICAL_SCANNER_H_
#define ROBOTSTXTBING_SRC_PHYSICAL_SCANNER_H_

#include <cstddef>
#include <optional>
#include <string_view>
#include <vector>

namespace robotstxtbing::detail {

struct BytePosition {
  std::size_t line;
  std::size_t byte_column;
  std::size_t byte_offset;
};

struct PhysicalLine {
  std::string_view payload;
  std::size_t line;
  std::size_t byte_offset;

  BytePosition position_at(std::size_t payload_offset) const noexcept {
    return {line, payload_offset + 1, byte_offset + payload_offset};
  }
};

enum class ScanStatus {
  scanned,
  body_limit_exceeded,
  line_length_limit_exceeded,
};

// Reads a body one physical line at a time and keeps none of them. next() gives
// the lines in order, then nothing: at the end of the body, or at the limit that
// status() names and limit_position() locates.
class PhysicalLineReader {
 public:
  explicit PhysicalLineReader(std::string_view body) noexcept;

  std::optional<PhysicalLine> next() noexcept;

  ScanStatus status() const noexcept { return status_; }
  BytePosition limit_position() const noexcept { return limit_position_; }

 private:
  void stop_at_limit(ScanStatus status, BytePosition position) noexcept;

  std::string_view body_;
  std::size_t line_start_ = 0;
  std::size_t line_number_ = 1;
  ScanStatus status_ = ScanStatus::scanned;
  BytePosition limit_position_{0, 0, 0};
};

struct ScanResult {
  ScanStatus status;
  std::vector<PhysicalLine> lines;
  BytePosition limit_position;
};

// All the lines at once: those before the limit when there is one.
ScanResult scan_physical_lines(std::string_view body);

}  // namespace robotstxtbing::detail

#endif  // ROBOTSTXTBING_SRC_PHYSICAL_SCANNER_H_
