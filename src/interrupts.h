// Ctrl-C and time limits inside a long match (#137).
//
// NOT part of any vendored snapshot. A match costs up to the URL's length
// times the rule's, for every URL and rule, so one call can run for minutes
// on a hostile robots.txt. R learns that the caller wants to stop only where
// it is asked.

#ifndef ROBOTSTXTR_INTERRUPTS_H_
#define ROBOTSTXTR_INTERRUPTS_H_

#include <cstddef>
#include <exception>

#include <cpp11.hpp>

namespace robotstxtr_binding {

// Asks R once the work done since the last time adds up. R answers a caller
// who wants to stop with an error, which cpp11 raises as a C++ exception. The
// vendored parsers free their buffers by hand, so the exception is kept until
// the parser has returned: Go() says to do no more work, and Rethrow() lets
// the error go on.
class InterruptCheck {
 public:
  // Counts `work`, about the byte comparisons to come. False once the caller
  // wants to stop.
  bool Go(std::size_t work) {
    if (stopped_) return false;
    work_ += work;
    if (work_ < kWorkPerCheck) return true;
    work_ = 0;
    try {
      cpp11::check_user_interrupt();
    } catch (...) {
      stopped_ = std::current_exception();
      return false;
    }
    return true;
  }

  void Rethrow() const {
    if (stopped_) std::rethrow_exception(stopped_);
  }

 private:
  // About a millisecond of matching.
  static constexpr std::size_t kWorkPerCheck = 1u << 20;

  std::size_t work_ = 0;
  std::exception_ptr stopped_;
};

}  // namespace robotstxtr_binding

#endif  // ROBOTSTXTR_INTERRUPTS_H_
