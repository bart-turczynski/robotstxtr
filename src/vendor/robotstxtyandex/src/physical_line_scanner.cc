#include "physical_line_scanner.h"

#include <string>

namespace robotstxtyandex::detail {

namespace {

// UTF-8 encoding of U+FEFF. Skipped at the start of the body only
// (accepted ydx-served-rl64-bom, Y1).
constexpr std::string_view kUtf8ByteOrderMark("\xEF\xBB\xBF", 3);

}  // namespace

PhysicalLineScan::PhysicalLineScan(std::string_view body) : bytes_(body) {
  std::size_t start = 0;
  if (std::string_view(bytes_).substr(0, kUtf8ByteOrderMark.size()) ==
      kUtf8ByteOrderMark) {
    start = kUtf8ByteOrderMark.size();
  }
  while (start < bytes_.size()) {
    // LF, CRLF and a CR not followed by LF each end one line (accepted
    // ydx-served-rl66-cr-cr-lf and ydx-served-rl68-lone-cr, Y6), so CR CR LF
    // is a CR-terminated line followed by an empty CRLF-terminated line.
    const std::size_t brk = bytes_.find_first_of("\r\n", start);
    std::size_t end = bytes_.size();
    std::size_t next_start = bytes_.size();
    PhysicalLineTerminator terminator = PhysicalLineTerminator::none;

    if (brk != std::string::npos) {
      end = brk;
      if (bytes_[brk] == '\n') {
        next_start = brk + 1;
        terminator = PhysicalLineTerminator::lf;
      } else if (brk + 1 < bytes_.size() && bytes_[brk + 1] == '\n') {
        next_start = brk + 2;
        terminator = PhysicalLineTerminator::crlf;
      } else {
        next_start = brk + 1;
        terminator = PhysicalLineTerminator::cr;
      }
    }

    lines_.push_back(
        {lines_.size() + 1, start, end, terminator});
    start = next_start;
  }
}

}  // namespace robotstxtyandex::detail
