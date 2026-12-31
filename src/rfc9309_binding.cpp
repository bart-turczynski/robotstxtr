// cpp11 binding: the rfc9309 matcher's innermost loop (#202, #219), one rule's
// tokens against one canonical target.
//
// This file is NOT part of any vendored snapshot, and it calls no engine code.
// It knows nothing of readings, groups or precedence: R/match-rfc9309-v1.R
// splits the rules into tokens, writes both sides in their canonical form and
// makes every decision (design/rfc9309-matcher.md section 3.2, step 4). What
// comes back for a rule and a target is what the decision reads: whether the
// rule matches, the most octets its literals can take up in a match, and the
// most octets of the target a match can take up, with letters compared as they
// are and with letter case folded.
//
// It also counts the work of section 2.4, to the last tenth of a unit: a row
// whose count passes the limit gets another basis, so the count is part of the
// answer. A unit is what 100 ns bought when the limit was chosen. Past the limit
// no count is read, and a rule is matched the short way where there is one.

#include <algorithm>
#include <climits>
#include <cstddef>
#include <cstring>
#include <numeric>
#include <string>
#include <string_view>
#include <utility>
#include <vector>

#include <cpp11.hpp>

#include "interrupts.h"

namespace {

using Check = robotstxtr_binding::InterruptCheck;

enum Op { kLiteral = 0, kStar = 1, kEnd = 2 };
enum Component { kPath = 0, kSeparator = 1, kQuery = 2 };

// The letters A to Z in lower case, whatever the locale.
inline char fold(char c) {
  return c >= 'A' && c <= 'Z' ? static_cast<char>(c - 'A' + 'a') : c;
}

std::string folded(const std::string& text) {
  std::string out(text);
  std::transform(out.begin(), out.end(), out.begin(), fold);
  return out;
}

// One token of a rule. A literal has a form for each component of the target;
// `text` is the number of its folded text where all three are one, else -1.
struct Token {
  int op = kLiteral;
  int text = -1;
  std::string form[3];
  std::string folded_form[3];
};

// `one_form` says that every literal of the rule has one form at all components.
struct Rule {
  std::vector<Token> tokens;
  bool folds = false;
  bool one_form = true;
};

// One canonical target. The path takes up its first `path` octets, the raw `?`
// the one after them, and the query the rest. `unit_start` says of each octet,
// and of the end, whether a unit starts there: only read for `star_unit`.
struct Target {
  std::string octets;
  std::string folded;
  int path = 0;
  const int* unit_start = nullptr;

  int size() const { return static_cast<int>(octets.size()); }
  Component component(int at) const {
    return at < path ? kPath : at == path ? kSeparator : kQuery;
  }
};

struct Match {
  bool found = false;
  int literal = 0;
  int consumed = 0;
};

std::vector<std::size_t> borders(const std::string& text) {
  std::vector<std::size_t> border(text.size(), 0);
  for (std::size_t i = 1, k = 0; i < text.size(); ++i) {
    while (k > 0 && text[i] != text[k]) k = border[k - 1];
    if (text[i] == text[k]) ++k;
    border[i] = k;
  }
  return border;
}

// Which prefixes of text end at the separator? Only the last text.size()
// octets can matter. No canonical form contains a zero byte.
std::vector<bool> touching(std::string_view in, const std::string& text) {
  const auto tail = in.substr(in.size() - std::min(in.size(), text.size()));
  const auto border = borders(text + '\0' + std::string(tail));
  std::vector<bool> fits(text.size() + 1);
  fits[0] = true;
  for (auto k = border.back(); k > 0; k = border[k - 1]) fits[k] = true;
  return fits;
}

// Finds the first place of `text` in `in` from `from` on, or npos, in time that
// grows with both lengths and not their product (Knuth, Morris and Pratt).
// `last` finds the last place instead, and with `starts` only a place it marks
// counts. `text` may not be empty, and never is: a literal token holds an octet
// or more. In a reversed query the start in the target is its end minus
// the position just past the reversed text.
std::size_t find_text(std::string_view in, const std::string& text,
                      std::size_t from, Check* check, bool last = false,
                      const int* starts = nullptr, int reverse_end = -1) {
  if (!check->Go(in.size() - from + text.size())) check->Rethrow();
  // Most texts are not in there at all, or soon found.
  const char* first = static_cast<const char*>(
      std::memchr(in.data() + from, text[0], in.size() - from));
  if (first == nullptr) return std::string::npos;
  from = static_cast<std::size_t>(first - in.data());
  if (!last && starts == nullptr && in.compare(from, text.size(), text) == 0) {
    return from;
  }
  const auto border = borders(text);
  std::size_t found = std::string::npos;
  for (std::size_t i = from, k = 0; i < in.size(); ++i) {
    while (k > 0 && in[i] != text[k]) k = border[k - 1];
    if (in[i] == text[k]) ++k;
    if (k < text.size()) continue;
    if (starts == nullptr || starts[reverse_end < 0 ? i + 1 - k
                                                   : reverse_end - (i + 1)]) {
      found = i + 1 - k;
      if (!last) return found;
    }
    k = border[k - 1];
  }
  return found;
}

// Matches a rule against a target from its first octet, over every way to
// place the rule's `*` at once. `at` holds, in ascending order, each position a
// next token can start at, and `count` the most octets the literals before it
// can have taken up. So a rule costs its length times the target's at most.
//
// Every step adds what it costs to `*work`: a fixed part, and a fifth of a unit
// for each position it looks at. Past `enough` nobody reads that count.
class Matcher {
 public:
  Matcher(const Target& target, bool star_by_unit, bool fold_case,
          double* work, double enough, Check* check)
      : target_(target),
        octets_(fold_case ? target.folded : target.octets),
        end_(target.size()),
        star_by_unit_(star_by_unit),
        fold_case_(fold_case),
        work_(work),
        enough_(enough),
        check_(check) {}

  Match Run(const Rule& rule) {
    at_.assign(1, 0);
    count_.assign(1, 0);
    int before = kLiteral;
    for (const Token& token : rule.tokens) {
      if (*work_ > enough_) {
        return rule.one_form || target_.path == end_ ? RunUncounted(rule)
                                                     : RunBoth(rule);
      }
      // A `*` right after another adds nothing.
      if (token.op == kStar && before == kStar) continue;
      before = token.op;
      if (!check_->Go(at_.size() + 1)) check_->Rethrow();
      *work_ += 50;
      if (token.op == kStar) {
        Star();
      } else if (token.op == kEnd) {
        End();
      } else {
        Literal(token);
      }
      if (at_.empty()) return Match();
    }
    Match out;
    out.found = true;
    out.literal = *std::max_element(count_.begin(), count_.end());
    out.consumed = at_.back();
    return out;
  }

 private:
  // Run() without the count of the work, when path forms suffice: each text
  // between two `*` is put at the first place it can have, the last one at its
  // last. So a rule costs its length and the target's, not their product.
  Match RunUncounted(const Rule& rule) const {
    Match out;
    std::size_t at = 0;
    bool after_star = false;
    const std::size_t size = rule.tokens.size();
    for (std::size_t k = 0; k < size;) {
      if (rule.tokens[k].op == kStar) {
        after_star = true;
        ++k;
        continue;
      }
      std::string text;
      for (; k < size && rule.tokens[k].op == kLiteral; ++k) {
        const Token& token = rule.tokens[k];
        text += (fold_case_ ? token.folded_form : token.form)[kPath];
      }
      const bool to_end = k < size && rule.tokens[k].op == kEnd;
      if (to_end) ++k;
      if (at + text.size() > octets_.size()) return Match();
      const std::size_t end_place = octets_.size() - text.size();
      if (!after_star) {
        if (to_end && at != end_place) return Match();
      } else if (to_end) {
        if (star_by_unit_ && !target_.unit_start[end_place]) return Match();
        at = end_place;
      } else {
        at = find_text(octets_, text, at, check_, k == size,
                       star_by_unit_ ? target_.unit_start : nullptr);
        if (at == std::string::npos) return Match();
      }
      if (!check_->Go(text.size() + 1)) check_->Rethrow();
      if (octets_.compare(at, text.size(), text) != 0) return Match();
      at += text.size();
      out.literal += static_cast<int>(text.size());
      after_star = false;
    }
    out.found = true;
    out.consumed = after_star ? end_ : static_cast<int>(at);
    return out;
  }

  // With two forms, only a star or a literal question mark can take the
  // separator. Record the path count at each such token, then join it to
  // the query count there. The two maxima can come from different joins.
  Match RunBoth(const Rule& rule) {
    int n = 0;
    for (const Token& token : rule.tokens) {
      if (token.op == kEnd) break;
      ++n;
    }
    for (std::size_t i = n; i < rule.tokens.size(); ++i) {
      if (rule.tokens[i].op == kLiteral) return Match();
    }
    const bool anchored = static_cast<std::size_t>(n) < rule.tokens.size();
    Match out;
    std::vector<int> left(n, -1);
    auto path = [&](int k, int width, int) { left[k] = width; };
    auto query = [&](int k, int width, int consumed) {
      if (left[k] < 0) return;
      out.found = true;
      out.literal = std::max(out.literal, left[k] + width);
      out.consumed = std::max(out.consumed, consumed);
    };
    const std::string_view prefix(octets_.data(), target_.path);
    out = Scan(rule, n, anchored, false, prefix, path);
    if (std::all_of(left.begin(), left.end(), [](int x) { return x < 0; }))
      return out;
    if (reversed_.empty())
      reversed_.assign(octets_.rbegin(), octets_.rend() - target_.path - 1);
    Scan(rule, n, anchored, true, reversed_, query);
    return out;
  }

  // From either end, the first available place for a whole run leaves
  // the most room for the rest. A partial run must touch the separator.
  // A star tests the start of the run to its right, in either direction.
  template <class Join>
  Match Scan(const Rule& rule, int n, bool anchored, bool back,
             std::string_view in, Join join) const {
    const int step = back ? -1 : 1;
    const int stop = back ? -1 : n;
    bool movable = back && !anchored;
    int literal = 0, consumed = -1;
    std::size_t at = 0;
    std::vector<std::pair<int, std::size_t>> marks;
    auto crossings = [&](const std::string& text) {
      if (marks.empty()) return;
      const auto fits = touching(in.substr(at), text);
      for (auto [index, width] : marks) {
        if (!fits[width] || (!movable && width != in.size() - at)) continue;
        if (!back && movable && star_by_unit_ &&
            !target_.unit_start[in.size() - width]) continue;
        // Count the separator once, on the path side.
        const int bytes = static_cast<int>(width);
        int end = consumed;
        if (back && end < 0) end = target_.path + 1 + bytes;
        join(index, literal + bytes + !back, end);
      }
    };
    auto place = [&](const std::string& text, bool last) {
      if (at + text.size() > in.size()) return false;
      if (!movable) {
        if (back && star_by_unit_ && !target_.unit_start[end_ - text.size()])
          return false;
        return in.compare(at, text.size(), text) == 0;
      }
      if (text.empty()) return true;
      at = find_text(in, text, at, check_, last,
                     star_by_unit_ ? target_.unit_start : nullptr,
                     back ? end_ : -1);
      return at != std::string::npos;
    };
    for (int k = back ? n - 1 : 0; k != stop;) {
      std::string text;
      marks.clear();
      while (k != stop && rule.tokens[k].op == kLiteral) {
        const Token& token = rule.tokens[k];
        const auto form = fold_case_ ? token.folded_form : token.form;
        if (form[kSeparator] == "?") marks.emplace_back(k, text.size());
        const auto& part = form[back ? kQuery : kPath];
        if (back) text.append(part.rbegin(), part.rend());
        else text += part;
        k += step;
      }
      if (!check_->Go(text.size() + 1)) check_->Rethrow();
      crossings(text);
      if (k == stop && (back || anchored)) break;
      if (!place(text, k == stop)) break;
      if (back && consumed < 0) consumed = end_ - at;
      at += text.size();
      literal += static_cast<int>(text.size());
      if (k == stop) return Match{true, literal, static_cast<int>(at)};
      join(k, literal, consumed);
      movable = true;
      k += step;
    }
    return Match();
  }

  // Every position from the first one on, with the largest count before it.
  void Star() {
    const int first = at_[0];
    const int reached = end_ - first + 1;
    if (!check_->Go(reached)) check_->Rethrow();
    *work_ = *work_ + 100 + reached / 5.0;
    next_at_.resize(reached);
    next_count_.resize(reached);
    int most = 0;
    std::size_t kept = 0;
    std::size_t k = 0;
    for (int at = first; at <= end_; ++at) {
      if (k < at_.size() && at_[k] == at) most = std::max(most, count_[k++]);
      next_at_[kept] = at;
      next_count_[kept] = most;
      kept += !star_by_unit_ || target_.unit_start[at];
    }
    next_at_.resize(kept);
    next_count_.resize(kept);
    at_.swap(next_at_);
    count_.swap(next_count_);
  }

  void End() {
    if (at_.back() != end_) {
      at_.clear();
      return;
    }
    // assign() may write over the element before it reads it.
    const int count = count_.back();
    at_.assign(1, end_);
    count_.assign(1, count);
  }

  void Literal(const Token& token) {
    const std::string* form = fold_case_ ? token.folded_form : token.form;
    next_at_.clear();
    next_count_.clear();
    if (token.text >= 0) {
      Step(form[kPath], 0, at_.size());
    } else {
      *work_ = *work_ + 50 + at_.size() / 5.0;
      // The positions are in order, and so are the components. A form here is
      // one octet or one escape, and the `?` between the path and the query is
      // part of no escape, so the ends are in order too.
      std::size_t to = at_.size();
      while (to > 0 && at_[to - 1] >= end_) --to;
      const bool one = to > 0 && target_.component(at_[0]) ==
                                     target_.component(at_[to - 1]);
      for (std::size_t from = 0; from < to;) {
        const Component component = target_.component(at_[from]);
        std::size_t next = from + 1;
        while (next < to && target_.component(at_[next]) == component) ++next;
        if (one) {
          // Told apart already, so all positions are looked at, the end too.
          Step(form[component], 0, at_.size());
        } else {
          *work_ = *work_ + 100 + at_.size() / 5.0;
          Step(form[component], from, next);
        }
        from = next;
      }
    }
    at_.swap(next_at_);
    count_.swap(next_count_);
  }

  // The positions `from` to `to` of `at_` that `form` starts at, moved past it.
  // As in Google's matcher, each octet of the form is compared at the positions
  // still left; the last one left is compared in one step.
  void Step(const std::string& form, std::size_t from, std::size_t to) {
    const int width = static_cast<int>(form.size());
    *work_ = *work_ + 50 + (to - from) / 5.0;
    while (to > from && at_[to - 1] + width > end_) --to;
    hits_.resize(to - from);
    std::iota(hits_.begin(), hits_.end(), from);
    int octet = 0;
    while (hits_.size() > 1 && octet < width) {
      if (!check_->Go(hits_.size())) check_->Rethrow();
      *work_ = *work_ + 10 + hits_.size() / 5.0;
      std::size_t left = 0;
      for (const std::size_t k : hits_) {
        hits_[left] = k;
        left += octets_[at_[k] + octet] == form[octet];
      }
      hits_.resize(left);
      ++octet;
    }
    if (hits_.size() == 1 &&
        octets_.compare(at_[hits_[0]] + octet, width - octet, form, octet,
                        width - octet) != 0) {
      hits_.clear();
    }
    for (const std::size_t k : hits_) {
      next_at_.push_back(at_[k] + width);
      next_count_.push_back(count_[k] + width);
    }
  }

  const Target& target_;
  const std::string& octets_;
  std::string reversed_;
  const int end_;
  const bool star_by_unit_;
  const bool fold_case_;
  double* work_;
  const double enough_;
  Check* check_;
  std::vector<int> at_, count_, next_at_, next_count_;
  std::vector<std::size_t> hits_;
};

// Rules that cannot match are told apart before any is matched. Both tests only
// rule out, and compare folded text, which matches wherever the text as written
// does.
class Filter {
 public:
  Filter(const std::vector<std::string>& texts, Check* check)
      : texts_(texts), seen_(texts.size(), 0), there_(texts.size()),
        check_(check) {}

  void Start(const Target& target) {
    target_ = &target;
    ++round_;
  }

  bool MayMatch(const Rule& rule) {
    // The literals before the rule's first `*` or `$` must start the target.
    // They are compared up to the end of its path, where the path forms hold.
    int at = 0;
    for (const Token& token : rule.tokens) {
      if (token.op != kLiteral || at >= target_->path) break;
      const std::string& form = token.folded_form[kPath];
      const int size =
          std::min(static_cast<int>(form.size()), target_->path - at);
      if (target_->folded.compare(at, size, form, 0, size) != 0) return false;
      at += size;
    }
    // A literal with one form at every component must occur somewhere.
    for (const Token& token : rule.tokens) {
      if (token.text >= 0 && !Occurs(token.text)) return false;
    }
    return true;
  }

 private:
  bool Occurs(int text) {
    if (seen_[text] != round_) {
      seen_[text] = round_;
      there_[text] = find_text(target_->folded, texts_[text], 0, check_) !=
                     std::string::npos;
    }
    return there_[text];
  }

  const std::vector<std::string>& texts_;
  std::vector<int> seen_;
  std::vector<bool> there_;
  const Target* target_ = nullptr;
  int round_ = 0;
  Check* check_;
};

}  // namespace

// Matches rules against canonical targets, each with each. `tokens` has a row
// per token: `op`, `text` (the number of its text in `texts`, 0 for none), and
// `path`, `separator` and `query`, a literal's form at each component. A rule's
// tokens are the `size` ones from `first` on; `folds` says whether folding
// letter case changes any of its forms. `targets` holds the octets of all
// targets, each one's `first` octet and `size`, the size of its `path`, and
// `unit_start`, empty unless a `*` may stop at the start of a unit only. `rows`
// has an entry for each `target` to match: what it has cost so far (`work`) and
// the cost past which its count is no longer read (`enough`).
//
// Returns a row per rule and target that match: `row` and `rule`, numbers in
// `rows` and among the rules, and the counts, NA where they don't match with
// letters as written; and the `work` of each of `rows`.
[[cpp11::register]]
cpp11::writable::list robotstxtr_rfc9309_match_(
    cpp11::list tokens, cpp11::list rules, cpp11::list targets,
    cpp11::list rows) {
  const cpp11::integers op(tokens["op"]), text(tokens["text"]);
  const cpp11::strings forms[3] = {cpp11::strings(tokens["path"]),
                                   cpp11::strings(tokens["separator"]),
                                   cpp11::strings(tokens["query"])};
  const cpp11::integers first(rules["first"]), size(rules["size"]);
  const cpp11::logicals folds(rules["folds"]);
  std::vector<Rule> rule(first.size());
  for (std::size_t r = 0; r < rule.size(); ++r) {
    rule[r].folds = folds[r] == TRUE;
    rule[r].tokens.resize(size[r]);
    for (int k = 0; k < size[r]; ++k) {
      Token& token = rule[r].tokens[k];
      const int from = first[r] - 1 + k;
      token.op = op[from];
      token.text = text[from] - 1;
      if (token.op == kLiteral && token.text < 0) rule[r].one_form = false;
      for (int component = kPath; component <= kQuery; ++component) {
        token.form[component] = CHAR(STRING_ELT(forms[component], from));
        token.folded_form[component] = folded(token.form[component]);
      }
    }
  }
  const cpp11::strings texts(tokens["texts"]);
  std::vector<std::string> wanted(texts.size());
  for (std::size_t k = 0; k < wanted.size(); ++k) {
    wanted[k] = CHAR(STRING_ELT(texts, k));
  }
  const cpp11::raws octets(targets["octets"]);
  const char* bytes = reinterpret_cast<const char*>(RAW(octets));
  const cpp11::integers target_first(targets["first"]);
  const cpp11::integers target_size(targets["size"]);
  const cpp11::integers target_path(targets["path"]);
  const cpp11::logicals unit_start(targets["unit_start"]);
  const bool star_by_unit = unit_start.size() > 0;

  const cpp11::integers target_of(rows["target"]);
  const cpp11::doubles work(rows["work"]), enough(rows["enough"]);

  std::vector<int> out_row, out_rule, out_count[4];
  cpp11::writable::doubles out_work(work);
  Check check;
  Filter filter(wanted, &check);
  for (R_xlen_t i = 0; i < target_of.size(); ++i) {
    const int row = target_of[i] - 1;
    const int from = target_first[row] - 1;
    // The end of a target is a position too, and all positions are `int`. A size
    // past `int` comes from R as NA, which is negative.
    const int octet_count = target_size[row];
    if (octet_count < 0 || octet_count == INT_MAX) {
      cpp11::stop("A request target of 2^31 - 1 octets or more is refused");
    }
    Target target;
    target.octets.assign(bytes + from, octet_count);
    target.folded = folded(target.octets);
    target.path = target_path[row];
    // Each target has one entry more than octets, for its end.
    if (star_by_unit) target.unit_start = LOGICAL(unit_start) + from + row;
    const bool target_folds = target.folded != target.octets;
    double spent = work[i];
    filter.Start(target);
    Matcher as_written(target, star_by_unit, false, &spent, enough[i], &check);
    Matcher in_any_case(target, star_by_unit, true, &spent, enough[i], &check);
    for (std::size_t r = 0; r < rule.size(); ++r) {
      if (!check.Go(rule[r].tokens.size() + 1)) check.Rethrow();
      if (!filter.MayMatch(rule[r])) continue;
      // What a rule takes however short it is.
      spent += 1500;
      const Match exact = as_written.Run(rule[r]);
      // Where folding changes neither side, it changes no count.
      const Match any_case = rule[r].folds || target_folds
                                 ? in_any_case.Run(rule[r])
                                 : exact;
      if (!exact.found && !any_case.found) continue;
      out_row.push_back(static_cast<int>(i) + 1);
      out_rule.push_back(static_cast<int>(r) + 1);
      out_count[0].push_back(exact.found ? exact.literal : NA_INTEGER);
      out_count[1].push_back(exact.found ? exact.consumed : NA_INTEGER);
      out_count[2].push_back(any_case.found ? any_case.literal : NA_INTEGER);
      out_count[3].push_back(any_case.found ? any_case.consumed : NA_INTEGER);
    }
    out_work[i] = spent;
  }

  using cpp11::literals::operator"" _nm;
  return cpp11::writable::list(
      {"row"_nm = out_row, "rule"_nm = out_rule,
       "literal"_nm = out_count[0], "consumed"_nm = out_count[1],
       "literal_folded"_nm = out_count[2],
       "consumed_folded"_nm = out_count[3], "work"_nm = out_work});
}
