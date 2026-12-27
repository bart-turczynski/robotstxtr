// cpp11 binding for the vendored googlebot robots.txt matcher.
//
// This file is NOT part of the vendored upstream snapshot; it is the R package's
// own glue and carries no Google/Apache header. The vendored engine
// (robots.{cc,h}, reporting_robots.{cc,h}) preserves its Apache-2.0 headers
// verbatim.
//
// Slice R1 surface: a scalar robots.txt body and scalar matcher user agent
// are matched against a vector of URLs. Each element yields the matcher's
// allow/deny decision plus the upstream one-based matching line, computed from a
// single matcher run per URL so the R layer can classify the happy-path
// decision_source (rule_allow / rule_disallow / default_allow) without a second
// pass. matching_line() itself is not surfaced as the R-facing matched_line
// column here; that (and full callback correlation) is slice R3.
//
// The batch surface (ROBO-iooslxvj): robotstxtr_google_eval_batch_() parses
// each distinct body once and answers every (URL, product token) row that
// selects it. See the comment above it. robotstxtr_batch_body_groups_() at
// the end serves the shared batch module (R/matcher-batch-v1.R) of all three
// engines: it only groups bodies, and touches no engine.
//
// The crawler-token layer (ROBO-fbbmvbob): robotstxtr_crawler_row_()
// and the batch run a second matcher for a crawler's parent token and read
// ever_seen_specific_agent() and disallow_ignore_global(), so the v1 google
// ruleset can follow Google's crawler tokens. The two single-token functions
// first below stay as they are, for the legacy functions.

#include <cstddef>
#include <memory>
#include <string>
#include <string_view>
#include <unordered_map>
#include <utility>
#include <vector>

#include <cpp11.hpp>

#include "binding_bytes.h"
#include "interrupts.h"
#include "robots.h"

namespace googlebot {
// Defined in the vendored robots.cc outside its anonymous namespace ("to allow
// testing") but not declared by robots.h. Declared here, not in the vendored
// header, so the vendored sources stay untouched.
std::string GetPathParamsQuery(const std::string& url);
}  // namespace googlebot

namespace {

// Google's matcher, which the caller can stop (#137): from then on it passes
// over the rules that are left, and Allowed() raises R's error once the parse
// is over.
class StoppableMatcher : public googlebot::RobotsMatcher {
 public:
  bool Allowed(std::string_view body, const std::string& agent,
               const std::string& url) {
    url_size_ = url.size();
    check_.Go(body.size());
    const bool allowed = OneAgentAllowedByRobots(body, agent, url);
    check_.Rethrow();
    return allowed;
  }

 protected:
  void HandleAllow(int line_num, std::string_view value) override {
    if (check_.Go(url_size_ * value.size())) {
      RobotsMatcher::HandleAllow(line_num, value);
    }
  }
  void HandleDisallow(int line_num, std::string_view value) override {
    if (check_.Go(url_size_ * value.size())) {
      RobotsMatcher::HandleDisallow(line_num, value);
    }
  }

 private:
  std::size_t url_size_ = 0;
  robotstxtr_binding::InterruptCheck check_;
};

}  // namespace

// Returns TRUE/FALSE per URL: is `url` allowed for `user_agent` under `body`.
[[cpp11::register]]
cpp11::writable::logicals robotstxtr_allowed_text_(std::string body,
                                                   cpp11::strings url,
                                                   std::string user_agent) {
  cpp11::writable::logicals out(static_cast<R_xlen_t>(url.size()));
  StoppableMatcher matcher;
  const std::string_view body_view(body);
  for (R_xlen_t i = 0; i < static_cast<R_xlen_t>(url.size()); ++i) {
    const std::string u(url[i]);
    const bool allowed = matcher.Allowed(body_view, user_agent, u);
    out[i] = allowed ? TRUE : FALSE;
  }
  return out;
}

// Returns the upstream one-based matching line per URL, or 0 when no directive
// matched (the matcher's own sentinel). Used by R only to split rule_allow from
// default_allow; the R-facing matched_line column stays NA until slice R3.
[[cpp11::register]]
cpp11::writable::integers robotstxtr_matching_line_text_(std::string body,
                                                         cpp11::strings url,
                                                         std::string user_agent) {
  cpp11::writable::integers out(static_cast<R_xlen_t>(url.size()));
  StoppableMatcher matcher;
  const std::string_view body_view(body);
  for (R_xlen_t i = 0; i < static_cast<R_xlen_t>(url.size()); ++i) {
    const std::string u(url[i]);
    matcher.Allowed(body_view, user_agent, u);
    out[i] = matcher.matching_line();
  }
  return out;
}

namespace {

// Which token's group decided a crawler-aware row (ROBO-fbbmvbob). R maps
// these onto `group_token`: the caller's token, the parent token, "*", or NA.
enum GroupKind : int {
  kGroupNone = 0,    // a `*`-ignoring crawler with no group of its own
  kGroupOwn = 1,     // a group names the caller's token
  kGroupParent = 2,  // no group names it; one names its parent token
  kGroupGlobal = 3,  // no specific group: the `*` rules, if any
};

struct CrawlerDecision {
  bool allowed;
  int line;
  int group;
};

// The crawler-token layer over finished matchers (ROBO-fbbmvbob). `own` ran
// the caller's token; `parent` ran the parent token, or is null when the
// crawler lists none. "No specific group" is the matcher's own
// ever_seen_specific_agent(), never inferred from a decision, and groups are
// never merged: the own group wins, else the parent's, else `*`. A crawler
// that ignores `*` decides from its specific group alone
// (disallow_ignore_global()) and, with no group of its own, reports no line:
// matching_line() would report the `*` line there.
CrawlerDecision decide_crawler_row(const googlebot::RobotsMatcher& own,
                                   const googlebot::RobotsMatcher* parent,
                                   bool ignore_global) {
  if (own.ever_seen_specific_agent()) {
    const bool disallowed =
        ignore_global ? own.disallow_ignore_global() : own.disallow();
    return {!disallowed, own.matching_line(), kGroupOwn};
  }
  if (parent != nullptr && parent->ever_seen_specific_agent()) {
    return {!parent->disallow(), parent->matching_line(), kGroupParent};
  }
  if (ignore_global) {
    return {!own.disallow_ignore_global(), 0, kGroupNone};
  }
  return {!own.disallow(), own.matching_line(), kGroupGlobal};
}

}  // namespace

// One crawler-aware row (ROBO-fbbmvbob), the reference for the batch below:
// `url` (one string) under `body` for `agent`, with `parent` the parent
// token ("" for none) and `ignore` whether the crawler ignores `*`. Each
// token gets its own matcher and its own parse, as OneAgentAllowedByRobots()
// runs it. Returns `allowed`, `matching_line` (0 when no directive matched or
// none is reported) and `group` (GroupKind). The short argument names keep
// the generated R/cpp11.R within 80 columns.
[[cpp11::register]]
cpp11::writable::list robotstxtr_crawler_row_(std::string body,
                                              cpp11::strings url,
                                              std::string agent,
                                              std::string parent,
                                              bool ignore) {
  if (url.size() != 1) {
    cpp11::stop("`url` must be a single string");
  }
  const std::string u(url[0]);
  const std::string_view body_view(body);
  StoppableMatcher own;
  own.Allowed(body_view, agent, u);
  StoppableMatcher parent_matcher;
  const googlebot::RobotsMatcher* parent_ptr = nullptr;
  if (!parent.empty()) {
    parent_matcher.Allowed(body_view, parent, u);
    parent_ptr = &parent_matcher;
  }
  const CrawlerDecision d = decide_crawler_row(own, parent_ptr, ignore);
  using namespace cpp11::literals;
  return cpp11::writable::list({
      "allowed"_nm = cpp11::as_sexp(d.allowed),
      "matching_line"_nm = cpp11::as_sexp(d.line),
      "group"_nm = cpp11::as_sexp(d.group),
  });
}

namespace {

// One row's matcher. It overrides nothing: it only makes public the parse
// callbacks, InitUserAgentsAndPath() and seen_any_agent() that RobotsMatcher
// keeps protected, so that one parse can answer many rows. Each callback runs
// RobotsMatcher's own code on this row's path and agent, as AllowedByRobots()
// would on its own parse of the same body.
class RowMatcher : public googlebot::RobotsMatcher {
 public:
  using googlebot::RobotsMatcher::InitUserAgentsAndPath;
  using googlebot::RobotsMatcher::HandleRobotsStart;
  using googlebot::RobotsMatcher::HandleUserAgent;
  using googlebot::RobotsMatcher::HandleAllow;
  using googlebot::RobotsMatcher::HandleDisallow;
  using googlebot::RobotsMatcher::seen_any_agent;
};

// One line that a RobotsMatcher acts on. It ignores the parser's other calls.
struct RecordedLine {
  enum Type { kUserAgent, kAllow, kDisallow } type;
  int number;
  // Its data() ends in a NUL, which RobotsMatcher::ExtractUserAgent relies on.
  std::string value;
};

// Keeps the lines of one parse, in order.
class LineRecorder : public googlebot::RobotsParseHandler {
 public:
  const std::vector<RecordedLine>& lines() const { return lines_; }

  void HandleRobotsStart() override {}
  void HandleRobotsEnd() override {}
  void HandleUserAgent(int line_num, std::string_view value) override {
    lines_.push_back({RecordedLine::kUserAgent, line_num, std::string(value)});
  }
  void HandleAllow(int line_num, std::string_view value) override {
    lines_.push_back({RecordedLine::kAllow, line_num, std::string(value)});
  }
  void HandleDisallow(int line_num, std::string_view value) override {
    lines_.push_back({RecordedLine::kDisallow, line_num, std::string(value)});
  }
  void HandleSitemap(int, std::string_view) override {}
  void HandleUnknownAction(int, std::string_view, std::string_view) override {}

 private:
  std::vector<RecordedLine> lines_;
};

// The lines that can change what a matcher for `agents` (one product token)
// answers, whatever the path (#149). Google's own code reads each User-agent
// line. A rule before which no agent was seen changes nothing, nor does a
// User-agent line with no agent seen before or after it. Where a line names the
// token, no answer reads the `*` rules, so `nobody` stands in for each `*`
// line: it ends the group before it, as that line does, and names no crawler.
std::vector<const RecordedLine*> lines_for_agent(
    const std::vector<RecordedLine>& lines,
    const std::vector<std::string>& agents, const RecordedLine& nobody,
    robotstxtr_binding::InterruptCheck* check) {
  RowMatcher one;
  one.InitUserAgentsAndPath(&agents, "/");
  const auto names = [&](const RecordedLine& line) {
    one.HandleRobotsStart();
    one.HandleUserAgent(line.number, line.value);
    return one.ever_seen_specific_agent();
  };
  std::vector<const RecordedLine*> out;
  bool named = false;
  for (const RecordedLine& line : lines) {
    if (!check->Go(line.value.size() + 1)) return out;
    if (line.type == RecordedLine::kUserAgent && names(line)) {
      // `nobody` would name an empty token.
      named = !agents[0].empty();
      break;
    }
  }
  RowMatcher matcher;
  matcher.InitUserAgentsAndPath(&agents, "/");
  for (const RecordedLine& line : lines) {
    if (!check->Go(line.value.size() + 1)) return out;
    const bool before = matcher.seen_any_agent();
    if (line.type != RecordedLine::kUserAgent) {
      if (before) {
        // The shortest rule: this matcher only follows the groups.
        matcher.HandleDisallow(line.number, "");
        out.push_back(&line);
      }
      continue;
    }
    const RecordedLine* read = &line;
    if (named && !names(line) && one.seen_any_agent()) read = &nobody;
    matcher.HandleUserAgent(read->number, read->value);
    if (before || matcher.seen_any_agent()) out.push_back(read);
  }
  return out;
}

// Puts `lines` to `matcher`, whose path has `path_size` bytes: with a rule's
// length that says what the match costs, so that a caller can stop in between
// (#137). The rules that are left are then passed over.
void read_lines(const std::vector<const RecordedLine*>& lines,
                std::size_t path_size, RowMatcher* matcher,
                robotstxtr_binding::InterruptCheck* check) {
  matcher->HandleRobotsStart();
  for (const RecordedLine* line : lines) {
    if (!check->Go(path_size * line->value.size())) return;
    switch (line->type) {
      case RecordedLine::kUserAgent:
        matcher->HandleUserAgent(line->number, line->value);
        break;
      case RecordedLine::kAllow:
        matcher->HandleAllow(line->number, line->value);
        break;
      case RecordedLine::kDisallow:
        matcher->HandleDisallow(line->number, line->value);
        break;
    }
  }
}

}  // namespace

// One URL as the batch's request target: the string cpp11 makes of it for the
// row path's `cpp11::strings url` (translated to UTF-8 by R, so a
// "bytes"-marked URL fails here exactly as it fails there), returned as a
// UTF-8 string whose bytes the batch module hands back as raw.
[[cpp11::register]]
cpp11::writable::strings robotstxtr_google_request_target_(
    cpp11::strings url) {
  if (url.size() != 1) {
    cpp11::stop("`url` must be a single string");
  }
  const std::string u(url[0]);
  cpp11::writable::strings out(1);
  // cpp11::r_string makes the CHARSXP (marked UTF-8) under unwind protection.
  out[0] = cpp11::r_string(u);
  return out;
}

// The Google batch (ROBO-iooslxvj): parse each DISTINCT body once and answer
// every row that selects it.
//
// `bodies` are the distinct matcher strings (already cut to Google's window
// and decoded by R: the strings the row path hands robotstxtr_allowed_text_);
// `ids` is the 1-based body per row; `agents` the product token per row;
// `urls` the full URL per row as raw bytes (raw(0) for none), from which
// the matcher's own GetPathParamsQuery() takes the path. Each row gets its own
// RobotsMatcher, set up as AllowedByRobots() sets it up. One ParseRobotsTxt()
// per body records its lines; each product token's lines are picked once
// (lines_for_agent()), and that token's matchers read only those (#149).
//
// The crawler-token layer (ROBO-fbbmvbob): `parents` is the parent token per
// row ("" for none) and `ignore_global` whether the row's crawler ignores
// `*`. A row with a parent gets a second matcher, for the parent token, on
// the same lines, so a body is still parsed once; decide_crawler_row()
// above picks between them as the row function does. A row with neither
// decides as AllowedByRobots() would. Returns, per row, `allowed`,
// `matching_line` (0 when no directive matched or none is reported) and
// `group` (GroupKind), plus the scalar `n_parse_calls`, the number of
// ParseRobotsTxt() runs.
//
// The per-row vectors come in one named list, `per_row` (`ids`, `agents`,
// `urls`, `parents`, `ignore_global`), which keeps the generated R/cpp11.R
// within 80 columns.
[[cpp11::register]]
cpp11::writable::list robotstxtr_google_eval_batch_(cpp11::strings bodies,
                                                    cpp11::list per_row) {
  const cpp11::integers ids(per_row["ids"]);
  const cpp11::strings agents(per_row["agents"]);
  const cpp11::list urls(per_row["urls"]);
  const cpp11::strings parents(per_row["parents"]);
  const cpp11::logicals ignore_global(per_row["ignore_global"]);
  const R_xlen_t n = ids.size();
  if (agents.size() != n || urls.size() != n || parents.size() != n ||
      ignore_global.size() != n) {
    cpp11::stop(
        "`ids`, `agents`, `urls`, `parents` and `ignore_global` need one "
        "element per row");
  }
  const R_xlen_t n_bodies = bodies.size();
  std::vector<std::vector<R_xlen_t>> rows_by_body(
      static_cast<std::size_t>(n_bodies));
  for (R_xlen_t i = 0; i < n; ++i) {
    const int id = ids[i];
    if (id == NA_INTEGER || id < 1 || id > n_bodies) {
      cpp11::stop("body id out of range at row %d", static_cast<int>(i + 1));
    }
    rows_by_body[static_cast<std::size_t>(id - 1)].push_back(i);
  }

  cpp11::writable::logicals allowed(n);
  cpp11::writable::integers matching_line(n);
  cpp11::writable::integers group(n);
  int n_parse_calls = 0;
  const RecordedLine nobody = {RecordedLine::kUserAgent, 0, "!"};
  robotstxtr_binding::InterruptCheck check;

  for (R_xlen_t b = 0; b < n_bodies; ++b) {
    const std::vector<R_xlen_t>& rows =
        rows_by_body[static_cast<std::size_t>(b)];
    const std::size_t k = rows.size();

    // Sized up front and never resized: `by_agent` holds the matchers of each
    // product token with a pointer to their row's path.
    std::vector<std::string> paths(k);
    std::vector<std::unique_ptr<RowMatcher>> owned(k);
    std::vector<std::unique_ptr<RowMatcher>> parent_owned(k);
    std::unordered_map<std::string,
                       std::vector<std::pair<RowMatcher*, const std::string*>>>
        by_agent;
    for (std::size_t j = 0; j < k; ++j) {
      const R_xlen_t i = rows[j];
      const std::string url =
          robotstxtr_binding::raw_sexp_to_bytes(urls[i]);
      paths[j] = googlebot::GetPathParamsQuery(url);
      owned[j] = std::make_unique<RowMatcher>();
      by_agent[std::string(agents[i])].push_back({owned[j].get(), &paths[j]});
      const std::string parent(parents[i]);
      if (!parent.empty()) {
        parent_owned[j] = std::make_unique<RowMatcher>();
        by_agent[parent].push_back({parent_owned[j].get(), &paths[j]});
      }
    }

    const std::string body(bodies[b]);
    cpp11::check_user_interrupt();
    LineRecorder recorder;
    googlebot::ParseRobotsTxt(std::string_view(body), &recorder);
    ++n_parse_calls;
    for (const auto& entry : by_agent) {
      const std::vector<std::string> agent(1, entry.first);
      const std::vector<const RecordedLine*> lines =
          lines_for_agent(recorder.lines(), agent, nobody, &check);
      check.Rethrow();
      for (const auto& reader : entry.second) {
        reader.first->InitUserAgentsAndPath(&agent, reader.second->c_str());
        read_lines(lines, reader.second->size(), reader.first, &check);
        check.Rethrow();
      }
    }

    for (std::size_t j = 0; j < k; ++j) {
      const R_xlen_t i = rows[j];
      const CrawlerDecision d = decide_crawler_row(
          *owned[j], parent_owned[j].get(), ignore_global[i] == TRUE);
      allowed[i] = d.allowed ? TRUE : FALSE;
      matching_line[i] = d.line;
      group[i] = d.group;
    }
  }

  using namespace cpp11::literals;
  return cpp11::writable::list({
      "allowed"_nm = allowed,
      "matching_line"_nm = matching_line,
      "group"_nm = group,
      "n_parse_calls"_nm = cpp11::as_sexp(n_parse_calls),
  });
}

// The shared batch module's body grouping (ROBO-iooslxvj), for every engine:
// for each element of `bodies`, the 1-based id of its group, ids numbered in
// order of first appearance. Raw bodies group on their exact bytes alone
// (embedded NUL, invalid UTF-8 and attributes are just bytes and ignored);
// the bytes of each distinct R object are hashed once, and a later element
// that is the same object takes its group at once, so rows that share one
// body object cost one lookup each. Any other element (NULL included) is a
// group of its own, never joined, so the engine sees it and refuses it.
[[cpp11::register]]
cpp11::writable::integers robotstxtr_batch_body_groups_(cpp11::list bodies) {
  const R_xlen_t n = bodies.size();
  cpp11::writable::integers out(n);
  std::unordered_map<SEXP, int> by_object;
  // Views into the bodies' own bytes, which `bodies` keeps alive.
  std::unordered_map<std::string_view, int> by_bytes;
  int groups = 0;
  for (R_xlen_t i = 0; i < n; ++i) {
    SEXP body = bodies[i];
    if (TYPEOF(body) != RAWSXP) {
      out[i] = ++groups;
      continue;
    }
    const auto same_object = by_object.find(body);
    if (same_object != by_object.end()) {
      out[i] = same_object->second;
      continue;
    }
    const R_xlen_t size = Rf_xlength(body);
    const std::string_view bytes(
        size == 0 ? "" : reinterpret_cast<const char*>(RAW(body)),
        static_cast<std::size_t>(size));
    const auto found = by_bytes.emplace(bytes, groups + 1);
    if (found.second) ++groups;
    by_object.emplace(body, found.first->second);
    out[i] = found.first->second;
  }
  return out;
}
