// cpp11 binding: checked raw-body robotstxtyandex batch evaluation (YI4b).
//
// This file is NOT part of the vendored upstream snapshot; it is the R package's
// own glue and carries no Google/Apache/Yandex header. It binds the vendored
// robotstxtyandex public API (Policy::Parse + Policy::MatcherFor) declared
// under vendor/robotstxtyandex/include (reached via the -Ivendor/... path in
// src/Makevars). A TokenMatcher gives the recorded tokens (YandexBot, its alias
// Yandex, YandexAdditionalBot) exactly EvaluateChecked's status and match, and
// any other in-grammar token the core's generic mode (ROBO-bqfdoimn,
// robotstxtyandex 0.3.0). It NEVER calls the legacy Policy::Evaluate(), and it
// NEVER calls the Google engine (googlebot / robots.cc) -- this path is
// engine-pure.
// It shares only the byte transport in binding_bytes.h (ROBO-iwmtdutk).
//
// Naming (deliberate): the registered native routine is named ENGINE-NEUTRALLY
// ("...evaluate_checked_batch...") with no "yandex" token, exactly like the
// YI4a request-target extractor. The YI3b invariant "no yandex native entry
// point is registered" is enforced by a grep over the registered routine NAMES
// (test-native-build-wiring-mzwcditw.R). The routine is not user-exported; the
// Yandex matcher adapter (match_yandex_v1(), R/match-yandex-v1.R) calls it
// through R/yandex-checked-batch.R.
//
// Lifetime & batching (integration spec section 8): the robots body is accepted
// as a length-bearing RAW value so embedded NUL and invalid UTF-8 reach
// Policy::Parse(std::string_view) byte-for-byte, with no NUL-terminated C string
// and no R character translation. Bodies are supplied ALREADY DISTINCT as a list
// of raw vectors; each distinct body is parsed EXACTLY ONCE into one owning
// Policy, and every row that selects that body (via the 1-based body_index
// grouping) is evaluated against the same Policy in a single native batch. The
// groups of a crawler are picked once for all its rows of a body (#149). Parse
// diagnostics are retained only for the call and never enter access semantics.
// Only OWNING R values are returned -- no external pointers, no retained views.
//
// Result surface (spec sections 10 & 11): per row the routine returns the exact
// native EvaluationStatus, the crawl decision, the exact DecisionSource, the
// matched rule line/type, and the matched rule value as BOTH an exact-byte raw
// list element AND a convenience UTF-8 character (NA when the bytes are not
// valid UTF-8 or contain an embedded NUL). raw(0) (present, empty value) and
// NULL (absent rule) are kept semantically distinct. matcher_input_bytes is the
// complete supplied body byte length; matcher_body_truncated maps from the
// standalone implementation_limit diagnostic. An evaluated row also carries the
// selection the matcher reports: its profile and its tier (named, wildcard,
// none), NA on every other row.

#include <algorithm>
#include <cstddef>
#include <cstdint>
#include <functional>
#include <numeric>
#include <optional>
#include <string>
#include <string_view>
#include <vector>

#include <cpp11.hpp>

#include "robotstxtyandex/parsed_policy.h"
#include "robotstxtyandex/policy.h"

#include "binding_bytes.h"

namespace {

// Byte transport shared with the other package bindings (binding_bytes.h);
// no engine logic is shared.
using robotstxtr_binding::bytes_to_raws;
using robotstxtr_binding::raw_sexp_to_bytes;
using robotstxtr_binding::value_utf8_or_na;

const char* status_name(robotstxtyandex::EvaluationStatus status) {
  switch (status) {
    case robotstxtyandex::EvaluationStatus::evaluated:
      return "evaluated";
    case robotstxtyandex::EvaluationStatus::invalid_request_target:
      return "invalid_request_target";
    case robotstxtyandex::EvaluationStatus::unsupported_crawler:
      return "unsupported_crawler";
  }
  return "evaluated";  // unreachable; all enumerators handled above.
}

const char* source_name(robotstxtyandex::DecisionSource source) {
  switch (source) {
    case robotstxtyandex::DecisionSource::rule_allow:
      return "rule_allow";
    case robotstxtyandex::DecisionSource::rule_disallow:
      return "rule_disallow";
    case robotstxtyandex::DecisionSource::effective_empty_disallow:
      return "effective_empty_disallow";
    case robotstxtyandex::DecisionSource::default_allow:
      return "default_allow";
  }
  return "default_allow";  // unreachable; all enumerators handled above.
}

// A parse produced the standalone implementation_limit diagnostic iff the body
// hit an engine implementation limit. This is the standalone signal the native
// surface maps to matcher_body_truncated. (The current vendored parser never
// emits this code, so the flag is FALSE in practice; the host-owned 512,000-byte
// size policy of spec section 12 (as amended 2026-11-28, ROBO-wjgpdpcv) runs
// BEFORE dispatch and never truncates and
// parses, so an over-limit body never reaches this binding at all.)
bool has_implementation_limit(
    const std::vector<robotstxtyandex::Diagnostic>& diagnostics) {
  for (const robotstxtyandex::Diagnostic& d : diagnostics) {
    if (d.code == robotstxtyandex::DiagnosticCode::implementation_limit) {
      return true;
    }
  }
  return false;
}

const char* selection_profile_name(
    robotstxtyandex::SelectionProfile profile) {
  switch (profile) {
    case robotstxtyandex::SelectionProfile::yandex_profile:
      return "yandex_profile";
    case robotstxtyandex::SelectionProfile::yandex_additional_bot_profile:
      return "yandex_additional_bot_profile";
    case robotstxtyandex::SelectionProfile::generic_token:
      return "generic_token";
  }
  return "generic_token";  // unreachable; all enumerators handled above.
}

const char* selection_tier_name(robotstxtyandex::SelectionTier tier) {
  switch (tier) {
    case robotstxtyandex::SelectionTier::named:
      return "named";
    case robotstxtyandex::SelectionTier::wildcard:
      return "wildcard";
    case robotstxtyandex::SelectionTier::none:
      return "none";
  }
  return "none";  // unreachable; all enumerators handled above.
}

}  // namespace

// Evaluate a batch of (crawler, request-target) rows against a set of distinct
// robots bodies using the checked robotstxtyandex token API
// (Policy::MatcherFor), parsing each distinct body exactly once.
//
// The routine is deliberately terse-named (see the header note) and is normally
// reached through the internal R wrapper yandex_evaluate_checked_batch(); the
// argument names here are short only to keep the generated cpp11 glue within the
// project 80-column lint budget.
//
// Inputs:
//   bodies   list of raw vectors -- the DISTINCT robots bodies (bytes exact).
//   ids      integer, one per row, 1-based index into `bodies` (row->body group).
//   agents   character, one per row -- the product token (crawler) to evaluate.
//   targets  list of raw vectors, one per row -- the exact request-target bytes
//            passed to TokenMatcher::Evaluate (byte-preserving).
//
// Returns a named list of equal-length per-row columns plus a scalar
// `n_parse_calls` (== number of distinct bodies parsed, an observable proof of
// parse-once batching). All returned values are owning and independent of the
// C++ state freed when the call returns.
[[cpp11::register]]
cpp11::list robotstxtr_checked_batch_(cpp11::list bodies, cpp11::integers ids,
                                      cpp11::strings agents,
                                      cpp11::list targets) {
  const R_xlen_t n_bodies = bodies.size();
  const R_xlen_t n_rows = ids.size();
  if (agents.size() != n_rows || targets.size() != n_rows) {
    cpp11::stop("crawlers and targets must have one element per row");
  }

  // Parse each DISTINCT body exactly once. Keep the owning body bytes alive for
  // the whole call: the parsed Policy may reference those bytes during matching.
  std::vector<std::string> body_bytes;
  std::vector<robotstxtyandex::ParseResult> parsed;
  std::vector<int> body_len;
  std::vector<int> body_truncated;  // 0/1
  body_bytes.reserve(static_cast<std::size_t>(n_bodies));
  parsed.reserve(static_cast<std::size_t>(n_bodies));
  body_len.reserve(static_cast<std::size_t>(n_bodies));
  body_truncated.reserve(static_cast<std::size_t>(n_bodies));
  for (R_xlen_t b = 0; b < n_bodies; ++b) {
    cpp11::check_user_interrupt();
    body_bytes.push_back(raw_sexp_to_bytes(bodies[b]));
    const std::string& bytes = body_bytes.back();
    parsed.push_back(robotstxtyandex::Policy::Parse(std::string_view(bytes)));
    body_len.push_back(static_cast<int>(bytes.size()));
    body_truncated.push_back(
        has_implementation_limit(parsed.back().diagnostics) ? 1 : 0);
  }

  cpp11::writable::strings native_evaluation_status(n_rows);
  cpp11::writable::logicals url_decision(n_rows);
  cpp11::writable::strings decision_source(n_rows);
  cpp11::writable::integers matched_line(n_rows);
  cpp11::writable::strings matched_rule_type(n_rows);
  cpp11::writable::strings matched_rule_value(n_rows);
  cpp11::writable::list matched_rule_value_raw(n_rows);  // NULL by default
  cpp11::writable::integers matcher_input_bytes(n_rows);
  cpp11::writable::logicals matcher_body_truncated(n_rows);
  cpp11::writable::list matcher_request_target_raw(n_rows);
  cpp11::writable::strings selection_profile(n_rows);
  cpp11::writable::strings selection_tier(n_rows);

  std::vector<std::size_t> row_body(static_cast<std::size_t>(n_rows));
  std::vector<SEXP> row_agent(static_cast<std::size_t>(n_rows));
  for (R_xlen_t r = 0; r < n_rows; ++r) {
    const int idx1 = ids[r];
    if (idx1 < 1 || static_cast<R_xlen_t>(idx1) > n_bodies) {
      cpp11::stop("body index out of range");
    }
    row_body[static_cast<std::size_t>(r)] = static_cast<std::size_t>(idx1 - 1);
    row_agent[static_cast<std::size_t>(r)] = static_cast<SEXP>(agents[r]);
  }
  // The rows of one body and one crawler are taken together, so one matcher at
  // a time serves them: a call with many crawlers never holds more. R keeps
  // equal strings once, so the address of a name tells crawlers apart, and
  // their order among each other doesn't matter: a column is filled by row.
  std::vector<std::size_t> order(static_cast<std::size_t>(n_rows));
  std::iota(order.begin(), order.end(), std::size_t{0});
  std::stable_sort(order.begin(), order.end(),
                   [&](std::size_t x, std::size_t y) {
                     return row_body[x] != row_body[y]
                                ? row_body[x] < row_body[y]
                                : std::less<SEXP>()(row_agent[x], row_agent[y]);
                   });
  std::optional<robotstxtyandex::TokenMatcher> matcher;
  std::size_t matcher_row = 0;  // the row `matcher` was made for

  for (const std::size_t row : order) {
    cpp11::check_user_interrupt();  // a time limit or Ctrl-C (#137)
    const R_xlen_t r = static_cast<R_xlen_t>(row);
    const std::size_t b = row_body[row];
    const std::string target = raw_sexp_to_bytes(targets[r]);

    // Per-body constants replicated onto every row that used this body.
    matcher_input_bytes[r] = body_len[b];
    matcher_body_truncated[r] =
        body_truncated[b] ? cpp11::r_bool(TRUE) : cpp11::r_bool(FALSE);
    matcher_request_target_raw[r] = bytes_to_raws(target);

    if (!matcher.has_value() || row_body[matcher_row] != b ||
        row_agent[matcher_row] != row_agent[row]) {
      matcher.reset();  // free the last one first
      matcher.emplace(parsed[b].policy.MatcherFor(std::string(agents[r])));
      matcher_row = row;
    }
    const robotstxtyandex::CheckedEvaluationResult result =
        matcher->Evaluate(target);

    native_evaluation_status[r] = status_name(result.status);
    selection_profile[r] = cpp11::r_string(NA_STRING);
    selection_tier[r] = cpp11::r_string(NA_STRING);
    // The matcher also has a selection when the target is invalid.
    if (result.status == robotstxtyandex::EvaluationStatus::evaluated) {
      const robotstxtyandex::TokenSelection& selection = *matcher->selection();
      selection_profile[r] = selection_profile_name(selection.profile);
      selection_tier[r] = selection_tier_name(selection.tier);
    }

    if (result.status != robotstxtyandex::EvaluationStatus::evaluated) {
      // Non-evaluated (unsupported_crawler, a token outside the grammar /
      // invalid_request_target). The standalone precedence -- unsupported over
      // invalid -- is decided inside the library; the adapter does NOT
      // re-prevalidate.
      url_decision[r] = cpp11::na<cpp11::r_bool>();
      decision_source[r] = cpp11::r_string(NA_STRING);
      matched_line[r] = NA_INTEGER;
      matched_rule_type[r] = "unknown";
      matched_rule_value[r] = cpp11::r_string(NA_STRING);
      // matched_rule_value_raw stays NULL (absent-rule representation).
      continue;
    }

    // Evaluated: a MatchResult is present.
    const robotstxtyandex::MatchResult& match = *result.match;
    url_decision[r] = match.allowed ? cpp11::r_bool(TRUE) : cpp11::r_bool(FALSE);
    decision_source[r] = source_name(match.source);

    if (!match.matched_rule.has_value()) {
      // default_allow: absent-rule representation (NULL raw, NA text, no line,
      // type "none").
      matched_line[r] = NA_INTEGER;
      matched_rule_type[r] = "none";
      matched_rule_value[r] = cpp11::r_string(NA_STRING);
      // matched_rule_value_raw stays NULL.
      continue;
    }

    // rule_allow / rule_disallow / effective_empty_disallow: retain the exact
    // original line, type, and value bytes. effective_empty_disallow keeps the
    // disallow type and its empty value (present raw(0), UTF-8 "") -- it is NOT
    // rewritten to rule_allow or default_allow.
    const robotstxtyandex::RuleMatch& rule = *match.matched_rule;
    matched_line[r] = static_cast<int>(rule.line);
    matched_rule_type[r] =
        (rule.type == robotstxtyandex::RuleType::allow) ? "allow" : "disallow";
    matched_rule_value[r] = value_utf8_or_na(rule.value);
    matched_rule_value_raw[r] = bytes_to_raws(rule.value);
  }

  using namespace cpp11::literals;
  return cpp11::writable::list({
      "native_evaluation_status"_nm = native_evaluation_status,
      "url_decision"_nm = url_decision,
      "decision_source"_nm = decision_source,
      "matched_line"_nm = matched_line,
      "matched_rule_type"_nm = matched_rule_type,
      "matched_rule_value"_nm = matched_rule_value,
      "matched_rule_value_raw"_nm = matched_rule_value_raw,
      "matcher_input_bytes"_nm = matcher_input_bytes,
      "matcher_body_truncated"_nm = matcher_body_truncated,
      "matcher_request_target_raw"_nm = matcher_request_target_raw,
      "selection_profile"_nm = selection_profile,
      "selection_tier"_nm = selection_tier,
      "n_parse_calls"_nm = cpp11::writable::integers({static_cast<int>(n_bodies)}),
  });
}

namespace {

const char* non_access_type_name(robotstxtyandex::NonAccessType type) {
  switch (type) {
    case robotstxtyandex::NonAccessType::sitemap:
      return "sitemap";
    case robotstxtyandex::NonAccessType::clean_param:
      return "clean_param";
    case robotstxtyandex::NonAccessType::host:
      return "host";
    case robotstxtyandex::NonAccessType::crawl_delay:
      return "crawl_delay";
  }
  return "sitemap";  // unreachable; all enumerators handled above.
}

const char* non_access_canonical_name(robotstxtyandex::NonAccessType type) {
  switch (type) {
    case robotstxtyandex::NonAccessType::sitemap:
      return "Sitemap";
    case robotstxtyandex::NonAccessType::clean_param:
      return "Clean-param";
    case robotstxtyandex::NonAccessType::host:
      return "Host";
    case robotstxtyandex::NonAccessType::crawl_delay:
      return "Crawl-delay";
  }
  return "Sitemap";  // unreachable; all enumerators handled above.
}

const char* diagnostic_code_name(robotstxtyandex::DiagnosticCode code) {
  using robotstxtyandex::DiagnosticCode;
  switch (code) {
    case DiagnosticCode::malformed_line:
      return "malformed_line";
    case DiagnosticCode::orphan_directive:
      return "orphan_directive";
    case DiagnosticCode::empty_user_agent:
      return "empty_user_agent";
    case DiagnosticCode::invalid_rule:
      return "invalid_rule";
    case DiagnosticCode::unsupported_directive:
      return "unsupported_directive";
    case DiagnosticCode::ignored_directive:
      return "ignored_directive";
    case DiagnosticCode::implementation_limit:
      return "implementation_limit";
    case DiagnosticCode::unmatchable_rule:
      return "unmatchable_rule";
  }
  return "malformed_line";  // unreachable; all enumerators handled above.
}

std::string ascii_lower_str(std::string_view input) {
  std::string out(input);
  for (char& ch : out) {
    const unsigned char c = static_cast<unsigned char>(ch);
    if (c >= 'A' && c <= 'Z') {
      ch = static_cast<char>(c + ('a' - 'A'));
    }
  }
  return out;
}

// A group's keys as one ASCII string: each non-empty User-agent value with
// ASCII A-Z folded to a-z, unique and sorted bytewise, with `%`, `,`, every
// ASCII control (DEL included) and every byte from 0x80 written as upper-case
// `%XX`, then joined by ",". Matches Bing's key convention so group_key stays
// UTF-8 and splits back at ",".
std::string group_key_of(
    const std::vector<robotstxtyandex::ParsedUserAgent>& agents) {
  std::vector<std::string> keys;
  keys.reserve(agents.size());
  for (const robotstxtyandex::ParsedUserAgent& ua : agents) {
    if (!ua.value.empty()) {
      keys.push_back(ascii_lower_str(ua.value));
    }
  }
  std::sort(keys.begin(), keys.end());
  keys.erase(std::unique(keys.begin(), keys.end()), keys.end());
  static const char hex[] = "0123456789ABCDEF";
  std::string out;
  for (std::size_t k = 0; k < keys.size(); ++k) {
    if (k > 0) {
      out.push_back(',');
    }
    for (const char raw : keys[k]) {
      const unsigned char byte = static_cast<unsigned char>(raw);
      if (byte == '%' || byte == ',' || byte < 0x20 || byte >= 0x7f) {
        out.push_back('%');
        out.push_back(hex[byte >> 4]);
        out.push_back(hex[byte & 0x0f]);
      } else {
        out.push_back(raw);
      }
    }
  }
  return out;
}

int as_int_ydx(std::size_t x) { return static_cast<int>(x); }

cpp11::writable::list inventory_of_yandex(
    const robotstxtyandex::ParseResult& parsed, const cpp11::strings& tokens) {
  using namespace cpp11::literals;
  const robotstxtyandex::ParsedPolicy& inv = parsed.policy.parsed();

  const R_xlen_t n_groups = static_cast<R_xlen_t>(inv.groups.size());
  cpp11::writable::integers group_id(n_groups);
  cpp11::writable::integers group_line(n_groups);
  cpp11::writable::strings group_key(n_groups);
  cpp11::writable::list group_agents(n_groups);
  cpp11::writable::list agent_lines(n_groups);
  std::size_t total_rules = 0;
  for (R_xlen_t g = 0; g < n_groups; ++g) {
    const robotstxtyandex::ParsedGroup& group = inv.groups[g];
    total_rules += group.rules.size();
    group_id[g] = static_cast<int>(g) + 1;
    group_line[g] = as_int_ydx(group.start_line);
    const std::string key = group_key_of(group.user_agents);
    group_key[g] = cpp11::r_string(Rf_mkCharLenCE(
        key.data(), static_cast<int>(key.size()), CE_UTF8));
    const R_xlen_t n_agents = static_cast<R_xlen_t>(group.user_agents.size());
    cpp11::writable::list values(n_agents);
    cpp11::writable::integers lines(n_agents);
    for (R_xlen_t a = 0; a < n_agents; ++a) {
      values[a] = bytes_to_raws(group.user_agents[a].value);
      lines[a] = as_int_ydx(group.user_agents[a].line);
    }
    group_agents[g] = values;
    agent_lines[g] = lines;
  }

  const R_xlen_t n_rules = static_cast<R_xlen_t>(total_rules);
  cpp11::writable::integers rule_group(n_rules);
  cpp11::writable::strings rule_type(n_rules);
  cpp11::writable::list rule_value_raw(n_rules);
  cpp11::writable::strings rule_value_matched(n_rules);
  cpp11::writable::integers rule_line(n_rules);
  R_xlen_t r_idx = 0;
  for (R_xlen_t g = 0; g < n_groups; ++g) {
    const robotstxtyandex::ParsedGroup& group = inv.groups[g];
    for (const robotstxtyandex::ParsedAccessRule& rule : group.rules) {
      rule_group[r_idx] = static_cast<int>(g) + 1;
      rule_type[r_idx] =
          (rule.type == robotstxtyandex::RuleType::allow) ? "allow" : "disallow";
      rule_value_raw[r_idx] = bytes_to_raws(rule.value);
      rule_value_matched[r_idx] = value_utf8_or_na(rule.value);
      rule_line[r_idx] = as_int_ydx(rule.line);
      ++r_idx;
    }
  }

  const R_xlen_t n_other = static_cast<R_xlen_t>(inv.non_access_lines.size());
  cpp11::writable::strings other_type(n_other);
  cpp11::writable::list other_name(n_other);
  cpp11::writable::list other_value(n_other);
  cpp11::writable::integers other_line(n_other);
  for (R_xlen_t o = 0; o < n_other; ++o) {
    const robotstxtyandex::ParsedNonAccessLine& nal = inv.non_access_lines[o];
    other_type[o] = non_access_type_name(nal.type);
    const std::string cname(non_access_canonical_name(nal.type));
    other_name[o] = bytes_to_raws(cname);
    other_value[o] = bytes_to_raws(nal.value);
    other_line[o] = as_int_ydx(nal.line);
  }

  const R_xlen_t n_diag = static_cast<R_xlen_t>(inv.diagnostics.size());
  cpp11::writable::integers diag_line(n_diag);
  cpp11::writable::strings diag_code(n_diag);
  for (R_xlen_t d = 0; d < n_diag; ++d) {
    diag_line[d] = as_int_ydx(inv.diagnostics[d].location.line);
    diag_code[d] = diagnostic_code_name(inv.diagnostics[d].code);
  }

  const R_xlen_t n_tokens = tokens.size();
  cpp11::writable::list selected(n_tokens);
  for (R_xlen_t t = 0; t < n_tokens; ++t) {
    if (tokens[t] == NA_STRING) {
      continue;
    }
    const std::string token(tokens[t]);
    const robotstxtyandex::TokenMatcher matcher =
        parsed.policy.MatcherFor(token);
    if (!matcher.selection().has_value()) {
      continue;
    }
    const std::vector<robotstxtyandex::SelectedGroup>& groups =
        matcher.selection()->groups;
    const R_xlen_t n_used = static_cast<R_xlen_t>(groups.size());
    cpp11::writable::integers used(n_used);
    for (R_xlen_t u = 0; u < n_used; ++u) {
      used[u] = as_int_ydx(groups[u].start_line);
    }
    selected[t] = used;
  }

  return cpp11::writable::list({
      "groups"_nm = cpp11::writable::list({
          "group_id"_nm = group_id, "line"_nm = group_line,
          "group_key"_nm = group_key, "group_agents"_nm = group_agents,
          "agent_lines"_nm = agent_lines}),
      "rules"_nm = cpp11::writable::list({
          "group_id"_nm = rule_group, "type"_nm = rule_type,
          "value_raw"_nm = rule_value_raw,
          "value_matched"_nm = rule_value_matched, "line"_nm = rule_line}),
      "other_lines"_nm = cpp11::writable::list({
          "type"_nm = other_type, "name_raw"_nm = other_name,
          "value_raw"_nm = other_value, "line"_nm = other_line}),
      "diagnostics"_nm = cpp11::writable::list({
          "line"_nm = diag_line, "code"_nm = diag_code}),
      "selected"_nm = selected,
  });
}

}  // namespace

// Engine-neutrally named parse inventory binding for the vendored
// robotstxtyandex 0.4.0 Policy::parsed() API (ROBO-yvcpayax). Parses each
// distinct body once and returns owning R vectors for groups, rules,
// non-access lines, diagnostics, and per-token selected group start lines.
[[cpp11::register]]
cpp11::list robotstxtr_checked_inventory_(cpp11::list bodies,
                                          cpp11::strings tokens) {
  const R_xlen_t n_bodies = bodies.size();
  cpp11::writable::list out(n_bodies);
  for (R_xlen_t b = 0; b < n_bodies; ++b) {
    const std::string bytes = raw_sexp_to_bytes(bodies[b]);
    const robotstxtyandex::ParseResult parsed =
        robotstxtyandex::Policy::Parse(std::string_view(bytes));
    out[b] = inventory_of_yandex(parsed, tokens);
  }
  return out;
}
