#ifndef ROBOTSTXTYANDEX_SRC_ASCII_H_
#define ROBOTSTXTYANDEX_SRC_ASCII_H_

#include <cstddef>
#include <string_view>

// Locale-independent ASCII helpers shared by the lexing, IR, and selection
// stages. Only ASCII SP and HTAB count as syntax padding and only ASCII A-Z
// fold; no other byte is reinterpreted and the locale is never consulted.
namespace robotstxtyandex::detail {

inline bool IsSyntaxWhitespace(char byte) noexcept {
  return byte == ' ' || byte == '\t';
}

inline unsigned char FoldAscii(unsigned char byte) noexcept {
  if (byte >= static_cast<unsigned char>('A') &&
      byte <= static_cast<unsigned char>('Z')) {
    return static_cast<unsigned char>(byte + ('a' - 'A'));
  }
  return byte;
}

inline bool AsciiCaseEqual(std::string_view left,
                           std::string_view right) noexcept {
  if (left.size() != right.size()) {
    return false;
  }
  for (std::size_t index = 0; index < left.size(); ++index) {
    if (FoldAscii(static_cast<unsigned char>(left[index])) !=
        FoldAscii(static_cast<unsigned char>(right[index]))) {
      return false;
    }
  }
  return true;
}

}  // namespace robotstxtyandex::detail

#endif  // ROBOTSTXTYANDEX_SRC_ASCII_H_
