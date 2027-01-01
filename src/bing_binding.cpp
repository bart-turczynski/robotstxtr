// cpp11 binding: native robotstxtbing batch evaluation + request-target
// extractor + contract identity (ROBO-yhfjsbzo, BI4).
//
// This file is NOT part of the vendored upstream snapshot; it is the R package's
// own glue and carries no Bing/Apache header. It binds the vendored
// robotstxtbing public API (Policy::Parse + Policy::PrepareToken +
// contract_info) declared under vendor/robotstxtbing/include (reached via the
// -Ivendor/... path in src/Makevars). PrepareToken gives a recorded token
// (bingbot, adidxbot) exactly Policy::Evaluate's status and decision, and any
// other in-grammar token the core's generic mode (ROBO-bqfdoimn, robotstxtbing
// 0.2.0). It is engine-pure: it never calls the Google engine
// (robots.cc), the robotstxtyandex engine, or their URL behavior, and it shares
// no parser/matcher/URL-normalizer with them. It shares only the byte transport
// in binding_bytes.h (ROBO-iwmtdutk).
//
// The four registered routines are Bing-named (there is no "no bing native
// entry point" grep invariant; the Yandex one existed only because Yandex reused
// a single engine-neutral routine name). They are not user-exported; the Bing
// matcher adapter (match_bing_v1(), R/match-bing-v1.R) and the parse inventory
// (parse_inventory_v1(), R/parse-inventory-v1.R;
// Policy::inventory(SelectionProfile), ROBO-clmquwuo, ROBO-tteivedo) call them
// through R/bing-native.R.
//
// Lifetime & batching (spec section 8): the robots body is accepted as a
// length-bearing RAW value so embedded NUL and invalid UTF-8 reach
// Policy::Parse(std::string_view) byte-for-byte, with no NUL-terminated C string
// and no R character translation. Bodies are supplied ALREADY DISTINCT as a list
// of raw vectors; each distinct body is parsed EXACTLY ONCE. When a parse hits a
// core ceiling (ParseStatus != parsed) there is no Policy to evaluate and every
// row on that body carries the parse status with no decision. Otherwise every row
// selecting that body (via the 1-based body_index grouping) is evaluated against
// the same Policy, and a crawler's rules in it are picked and compiled once for
// all its rows (#149). Only OWNING R values are returned -- no external
// pointers, no retained views.
//
// Result surface (spec sections 10 & 11): per row the routine returns the exact
// native ParseStatus and EvaluationStatus, the crawl decision, the exact
// DecisionSource, the matched rule line/type, and the matched rule value as BOTH
// an exact-byte raw list element AND a convenience UTF-8 character (NA when the
// bytes are not valid UTF-8 or contain an embedded NUL). raw(0) (present, empty
// value) and NULL (absent rule) are kept semantically distinct. The reason and
// matcher_status mapping is a FACADE concern (BI5); this binding carries only the
// faithful native fields and never converts an absent decision to allow/disallow.
// It also carries the crawler's selection on an evaluated row: its profile and
// its tier (named, wildcard, none), NA on every other row.

#include <cstddef>
#include <cstdint>
#include <optional>
#include <string>
#include <string_view>
#include <vector>

#include <cpp11.hpp>

#include "robotstxtbing/diagnostic.h"
#include "robotstxtbing/inventory.h"
#include "robotstxtbing/policy.h"
#include "robotstxtbing/result.h"
#include "robotstxtbing/version.h"

#include "binding_bytes.h"
#include "binding_rows.h"

namespace {

// Byte transport shared with the other package bindings (binding_bytes.h);
// no engine logic is shared.
using robotstxtr_binding::bytes_to_raws;
using robotstxtr_binding::raw_sexp_to_bytes;
using robotstxtr_binding::value_utf8_or_na;

const char* parse_status_name(robotstxtbing::ParseStatus status) {
  switch (status) {
    case robotstxtbing::ParseStatus::parsed:
      return "parsed";
    case robotstxtbing::ParseStatus::body_limit_exceeded:
      return "body_limit_exceeded";
    case robotstxtbing::ParseStatus::line_length_limit_exceeded:
      return "line_length_limit_exceeded";
    case robotstxtbing::ParseStatus::record_limit_exceeded:
      return "record_limit_exceeded";
    case robotstxtbing::ParseStatus::rule_limit_exceeded:
      return "rule_limit_exceeded";
  }
  return "parsed";  // unreachable; all enumerators handled above.
}

const char* evaluation_status_name(robotstxtbing::EvaluationStatus status) {
  switch (status) {
    case robotstxtbing::EvaluationStatus::evaluated:
      return "evaluated";
    case robotstxtbing::EvaluationStatus::invalid_request_target:
      return "invalid_request_target";
    case robotstxtbing::EvaluationStatus::unsupported_profile:
      return "unsupported_profile";
    case robotstxtbing::EvaluationStatus::request_target_limit_exceeded:
      return "request_target_limit_exceeded";
    case robotstxtbing::EvaluationStatus::work_limit_exceeded:
      return "work_limit_exceeded";
  }
  return "evaluated";  // unreachable; all enumerators handled above.
}

const char* decision_source_name(robotstxtbing::DecisionSource source) {
  switch (source) {
    case robotstxtbing::DecisionSource::rule:
      return "rule";
    case robotstxtbing::DecisionSource::default_allow:
      return "default_allow";
  }
  return "default_allow";  // unreachable; all enumerators handled above.
}

const char* selection_profile_name(robotstxtbing::SelectionProfile profile) {
  switch (profile) {
    case robotstxtbing::SelectionProfile::bingbot_profile:
      return "bingbot_profile";
    case robotstxtbing::SelectionProfile::adidxbot_profile:
      return "adidxbot_profile";
    case robotstxtbing::SelectionProfile::generic_token:
      return "generic_token";
  }
  return "generic_token";  // unreachable; all enumerators handled above.
}

const char* selection_tier_name(robotstxtbing::SelectionTier tier) {
  switch (tier) {
    case robotstxtbing::SelectionTier::named:
      return "named";
    case robotstxtbing::SelectionTier::wildcard:
      return "wildcard";
    case robotstxtbing::SelectionTier::none:
      return "none";
  }
  return "none";  // unreachable; all enumerators handled above.
}

}  // namespace

// Evaluate a batch of (product_token, request-target) rows against a set of
// distinct robots bodies using the robotstxtbing public API
// (Policy::PrepareToken), parsing each distinct body exactly once.
//
// The argument names here are short only to keep the generated cpp11 glue within
// the project 80-column lint budget; the readable signature is the internal R
// wrapper bing_evaluate_batch().
//
// Inputs:
//   bodies   list of raw vectors -- the DISTINCT robots bodies (bytes exact).
//   ids      integer, one per row, 1-based index into `bodies` (row->body group).
//   agents   character, one per row -- the product token to evaluate.
//   targets  list of raw vectors, one per row -- the exact request-target bytes
//            passed to TokenEvaluator::Evaluate (byte-preserving).
//
// Returns a named list of equal-length per-row columns plus a scalar
// `n_parse_calls` (== number of distinct bodies parsed, an observable proof of
// parse-once batching). All returned values are owning and independent of the
// C++ state freed when the call returns.
[[cpp11::register]]
cpp11::list robotstxtr_bing_eval_batch_(cpp11::list bodies,
                                        cpp11::integers ids,
                                        cpp11::strings agents,
                                        cpp11::list targets) {
  const R_xlen_t n_bodies = bodies.size();
  const R_xlen_t n_rows = ids.size();
  if (agents.size() != n_rows || targets.size() != n_rows) {
    cpp11::stop("product tokens and targets must have one element per row");
  }

  // Parse each DISTINCT body exactly once. Keep the owning body bytes and the
  // owning ParseResult (which holds the Policy) alive for the whole call: the
  // Policy may reference the body bytes during matching.
  std::vector<std::string> body_bytes;
  std::vector<robotstxtbing::ParseResult> parsed;
  std::vector<int> body_len;
  body_bytes.reserve(static_cast<std::size_t>(n_bodies));
  parsed.reserve(static_cast<std::size_t>(n_bodies));
  body_len.reserve(static_cast<std::size_t>(n_bodies));
  for (R_xlen_t b = 0; b < n_bodies; ++b) {
    cpp11::check_user_interrupt();
    body_bytes.push_back(raw_sexp_to_bytes(bodies[b]));
    const std::string& bytes = body_bytes.back();
    parsed.push_back(robotstxtbing::Policy::Parse(std::string_view(bytes)));
    body_len.push_back(static_cast<int>(bytes.size()));
  }

  cpp11::writable::strings native_parse_status(n_rows);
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

  const robotstxtr_binding::BatchRows rows =
      robotstxtr_binding::batch_rows(ids, agents, n_bodies);
  std::optional<robotstxtbing::TokenEvaluator> evaluator;
  std::size_t evaluator_row = 0;  // the row `evaluator` was prepared for

  for (const std::size_t row : rows.order) {
    cpp11::check_user_interrupt();  // a time limit or Ctrl-C (#137)
    const R_xlen_t r = static_cast<R_xlen_t>(row);
    const std::size_t b = rows.body[row];
    const std::string target = raw_sexp_to_bytes(targets[r]);

    // Per-body / per-row constants. The Bing core never truncates a body (an
    // over-ceiling body yields ParseStatus::body_limit_exceeded and no Policy),
    // so matcher_body_truncated is structurally FALSE.
    matcher_input_bytes[r] = body_len[b];
    matcher_body_truncated[r] = cpp11::r_bool(FALSE);
    matcher_request_target_raw[r] = bytes_to_raws(target);
    native_parse_status[r] = parse_status_name(parsed[b].status);
    selection_profile[r] = cpp11::r_string(NA_STRING);
    selection_tier[r] = cpp11::r_string(NA_STRING);

    if (!parsed[b].policy.has_value()) {
      // A parse ceiling was hit: there is no Policy to evaluate. Every row on
      // this body is a non-decision carrying the parse status (spec section 8).
      native_evaluation_status[r] = cpp11::r_string(NA_STRING);
      url_decision[r] = cpp11::na<cpp11::r_bool>();
      decision_source[r] = cpp11::r_string(NA_STRING);
      matched_line[r] = NA_INTEGER;
      matched_rule_type[r] = "unknown";
      matched_rule_value[r] = cpp11::r_string(NA_STRING);
      // matched_rule_value_raw stays NULL (absent-rule representation).
      continue;
    }

    if (!evaluator.has_value() || !rows.same_matcher(evaluator_row, row)) {
      evaluator.reset();  // free the last one first
      evaluator.emplace(
          parsed[b].policy->PrepareToken(std::string(agents[r])));
      evaluator_row = row;
    }
    const robotstxtbing::EvaluationResult result = evaluator->Evaluate(target);
    native_evaluation_status[r] = evaluation_status_name(result.status);
    // The evaluator also has a selection when the target is invalid or over a
    // limit.
    if (result.status == robotstxtbing::EvaluationStatus::evaluated) {
      const robotstxtbing::TokenSelection& selection = *evaluator->selection();
      selection_profile[r] = selection_profile_name(selection.profile);
      selection_tier[r] = selection_tier_name(selection.tier);
    }

    if (result.status != robotstxtbing::EvaluationStatus::evaluated) {
      // unsupported_profile (a token outside the grammar) /
      // invalid_request_target / request_target_limit_exceeded /
      // work_limit_exceeded: no decision and no selection. The
      // precedence among these is decided inside the core; the adapter does not
      // re-prevalidate.
      url_decision[r] = cpp11::na<cpp11::r_bool>();
      decision_source[r] = cpp11::r_string(NA_STRING);
      matched_line[r] = NA_INTEGER;
      matched_rule_type[r] = "unknown";
      matched_rule_value[r] = cpp11::r_string(NA_STRING);
      // matched_rule_value_raw stays NULL.
      continue;
    }

    // Evaluated: a Decision is present.
    const robotstxtbing::Decision& decision = *result.decision;
    url_decision[r] = (decision.access == robotstxtbing::AccessDecision::allow)
                          ? cpp11::r_bool(TRUE)
                          : cpp11::r_bool(FALSE);
    decision_source[r] = decision_source_name(decision.source);

    if (!decision.matched_rule.has_value()) {
      // default_allow: absent-rule representation (NULL raw, NA text, no line,
      // type "none").
      matched_line[r] = NA_INTEGER;
      matched_rule_type[r] = "none";
      matched_rule_value[r] = cpp11::r_string(NA_STRING);
      // matched_rule_value_raw stays NULL.
      continue;
    }

    // A matched rule: retain the exact original line, type, and value bytes. An
    // effective empty Disallow surfaces natively as source = rule, access =
    // allow, type = disallow, value = "" (present raw(0), UTF-8 "") -- the
    // binding does NOT rewrite it; the reason is derived by the facade.
    const robotstxtbing::RuleMatch& rule = *decision.matched_rule;
    matched_line[r] = static_cast<int>(rule.line);
    matched_rule_type[r] =
        (rule.type == robotstxtbing::RuleType::allow) ? "allow" : "disallow";
    matched_rule_value[r] = value_utf8_or_na(rule.value);
    matched_rule_value_raw[r] = bytes_to_raws(rule.value);
  }

  using namespace cpp11::literals;
  return cpp11::writable::list({
      "native_parse_status"_nm = native_parse_status,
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
      "n_parse_calls"_nm =
          cpp11::writable::integers({static_cast<int>(n_bodies)}),
  });
}

// Convert one absolute HTTP(S) URL (UTF-8 bytes) into its origin-form request
// target, or NA_character_ on lexical failure (spec section 9). This is Bing's
// OWN extractor -- an independent lexical transform that reuses no Google or
// Yandex URL behavior. It removes only scheme and authority, substitutes "/"
// when no explicit path exists, retains the query delimiter and exact query
// spelling (including a bare, empty "?"), and excludes the fragment delimiter
// and fragment. Percent-escape case, literal Unicode (UTF-8) boundary bytes,
// duplicate slashes, dot segments, parameters (";"), and query order are all
// preserved byte-for-byte; nothing is percent-decoded, re-encoded, Unicode-
// normalized, case-folded, or dot-segment-resolved. A URL rejected by ordinary
// facade validation never reaches this extractor; the NA sentinel is mapped to
// invalid_request_target (no decision) by the facade (BI5).
[[cpp11::register]]
cpp11::writable::strings robotstxtr_bing_extract_request_target_(
    std::string url) {
  cpp11::writable::strings out(static_cast<R_xlen_t>(1));

  // 1. Exclude the fragment delimiter and everything after it.
  const std::size_t hash = url.find('#');
  const std::string no_fragment =
      (hash == std::string::npos) ? url : url.substr(0, hash);

  // 2. Locate the scheme/authority boundary "://". Its absence is a lexical
  //    failure, and so is a '/' or '?' in front of it: that URL has no scheme
  //    (RFC 3986 section 3.1), and the "://" is in its path or query (#141).
  const std::size_t scheme = no_fragment.find("://");
  if (scheme == std::string::npos ||
      no_fragment.find_first_of("/?") < scheme) {
    out[0] = cpp11::r_string(NA_STRING);
    return out;
  }
  const std::size_t authority_start = scheme + 3;

  // 3. The authority ends at the first '/' or '?' at or after its start (the
  //    fragment is already gone). Everything from that point on is the original
  //    path+query, copied verbatim -- no percent, dot-segment, slash, or
  //    Unicode rewriting.
  std::size_t path_query_start = no_fragment.size();
  for (std::size_t i = authority_start; i < no_fragment.size(); ++i) {
    const char c = no_fragment[i];
    if (c == '/' || c == '?') {
      path_query_start = i;
      break;
    }
  }
  const std::string path_query = no_fragment.substr(path_query_start);

  // 4. Substitute '/' when no explicit path exists, retaining any query
  //    (including a bare, empty '?').
  std::string target;
  if (path_query.empty()) {
    target = "/";
  } else if (path_query.front() == '?') {
    target = "/";
    target += path_query;
  } else {
    target = path_query;  // already begins with '/'
  }

  // 5. A produced target must be a non-empty, slash-prefixed string; otherwise
  //    signal lexical failure. (By construction the branches above guarantee
  //    this, but the guard makes the contract explicit.)
  if (target.empty() || target.front() != '/') {
    out[0] = cpp11::r_string(NA_STRING);
    return out;
  }

  // The output bytes are a contiguous slice of the input UTF-8 bytes (plus at
  // most a leading '/'), so they are valid UTF-8; mark them CE_UTF8 and carry
  // the exact byte length to preserve literal Unicode without re-encoding.
  out[0] = cpp11::r_string(Rf_mkCharLenCE(
      target.data(), static_cast<int>(target.size()), CE_UTF8));
  return out;
}

namespace {

const char* rule_status_name(robotstxtbing::InventoryRuleStatus status) {
  switch (status) {
    case robotstxtbing::InventoryRuleStatus::matchable:
      return "matchable";
    case robotstxtbing::InventoryRuleStatus::empty:
      return "empty";
    case robotstxtbing::InventoryRuleStatus::inert_member:
      return "inert_member";
    case robotstxtbing::InventoryRuleStatus::missing_leading_slash:
      return "missing_leading_slash";
  }
  return "matchable";  // unreachable; all enumerators handled above.
}

const char* other_kind_name(robotstxtbing::OtherLineKind kind) {
  switch (kind) {
    case robotstxtbing::OtherLineKind::user_agent:
      return "user_agent";
    case robotstxtbing::OtherLineKind::sitemap:
      return "sitemap";
    case robotstxtbing::OtherLineKind::crawl_delay:
      return "crawl_delay";
    case robotstxtbing::OtherLineKind::unknown:
      return "unknown";
  }
  return "unknown";  // unreachable; all enumerators handled above.
}

const char* diagnostic_code_name(robotstxtbing::DiagnosticCode code) {
  using robotstxtbing::DiagnosticCode;
  switch (code) {
    case DiagnosticCode::unknown_directive:
      return "unknown_directive";
    case DiagnosticCode::missing_colon:
      return "missing_colon";
    case DiagnosticCode::empty_field_name:
      return "empty_field_name";
    case DiagnosticCode::non_ascii_field_name:
      return "non_ascii_field_name";
    case DiagnosticCode::empty_user_agent:
      return "empty_user_agent";
    case DiagnosticCode::orphan_access_rule:
      return "orphan_access_rule";
    case DiagnosticCode::empty_access_rule:
      return "empty_access_rule";
    case DiagnosticCode::access_value_missing_slash:
      return "access_value_missing_slash";
    case DiagnosticCode::empty_sitemap:
      return "empty_sitemap";
    case DiagnosticCode::empty_crawl_delay:
      return "empty_crawl_delay";
    case DiagnosticCode::invalid_crawl_delay:
      return "invalid_crawl_delay";
    case DiagnosticCode::crawl_delay_overflow:
      return "crawl_delay_overflow";
    case DiagnosticCode::body_limit_exceeded:
      return "body_limit_exceeded";
    case DiagnosticCode::line_length_limit_exceeded:
      return "line_length_limit_exceeded";
    case DiagnosticCode::record_limit_exceeded:
      return "record_limit_exceeded";
    case DiagnosticCode::rule_limit_exceeded:
      return "rule_limit_exceeded";
  }
  return "unknown_directive";  // unreachable; all enumerators handled above.
}

// A group's keys as one ASCII string: each key (a whole folded User-agent
// value, any bytes) with `%`, `,`, every ASCII control (DEL included) and
// every byte from 0x80 written as an upper-case `%XX`, then joined by ",".
// The column stays valid UTF-8 and splits back into its keys at ",".
std::string escaped_key(const std::vector<std::string>& keys) {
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

int as_int(std::size_t x) { return static_cast<int>(x); }

// The profile whose reading of the body `reading` names: "bingbot", "adidxbot"
// or "canonical", the reading of every other token, which obeys no misspelled
// field name and no line without a colon (robotstxtbing 0.4.0, spec 9.2.4).
robotstxtbing::SelectionProfile reading_profile(const std::string& reading) {
  if (reading == "bingbot") {
    return robotstxtbing::SelectionProfile::bingbot_profile;
  }
  if (reading == "adidxbot") {
    return robotstxtbing::SelectionProfile::adidxbot_profile;
  }
  if (reading != "canonical") {
    cpp11::stop("reading must be \"canonical\", \"bingbot\" or \"adidxbot\"");
  }
  return robotstxtbing::SelectionProfile::generic_token;
}

// One parsed body's inventory as `profile` reads it, its diagnostics and its
// per-token selection, as owning R vectors.
cpp11::writable::list inventory_of(const robotstxtbing::ParseResult& parsed,
                                   const cpp11::strings& tokens,
                                   robotstxtbing::SelectionProfile profile) {
  using namespace cpp11::literals;
  cpp11::writable::strings status({parse_status_name(parsed.status)});
  if (!parsed.policy.has_value()) {
    return cpp11::writable::list({"parse_status"_nm = status});
  }
  const robotstxtbing::Policy& policy = *parsed.policy;
  const robotstxtbing::ParseInventory& inv = policy.inventory(profile);

  const R_xlen_t n_groups = static_cast<R_xlen_t>(inv.groups.size());
  cpp11::writable::integers group_id(n_groups);
  cpp11::writable::integers group_line(n_groups);
  cpp11::writable::strings group_key(n_groups);
  cpp11::writable::list group_agents(n_groups);
  cpp11::writable::list agent_lines(n_groups);
  for (R_xlen_t g = 0; g < n_groups; ++g) {
    const robotstxtbing::InventoryGroup& group = inv.groups[g];
    group_id[g] = as_int(group.id) + 1;
    group_line[g] = as_int(group.start_line);
    const std::string key = escaped_key(group.key);
    group_key[g] = cpp11::r_string(Rf_mkCharLenCE(
        key.data(), static_cast<int>(key.size()), CE_UTF8));
    const R_xlen_t n_agents = static_cast<R_xlen_t>(group.agents.size());
    cpp11::writable::list values(n_agents);
    cpp11::writable::integers lines(n_agents);
    for (R_xlen_t a = 0; a < n_agents; ++a) {
      values[a] = bytes_to_raws(group.agents[a].value_raw);
      lines[a] = as_int(group.agents[a].line);
    }
    group_agents[g] = values;
    agent_lines[g] = lines;
  }

  const R_xlen_t n_rules = static_cast<R_xlen_t>(inv.rules.size());
  cpp11::writable::integers rule_group(n_rules);
  cpp11::writable::strings rule_type(n_rules);
  cpp11::writable::list rule_value(n_rules);
  cpp11::writable::integers rule_offset(n_rules);
  cpp11::writable::integers rule_length(n_rules);
  cpp11::writable::integers rule_line(n_rules);
  cpp11::writable::strings rule_status(n_rules);
  for (R_xlen_t r = 0; r < n_rules; ++r) {
    const robotstxtbing::InventoryRule& rule = inv.rules[r];
    rule_group[r] =
        rule.group_id.has_value() ? as_int(*rule.group_id) + 1 : NA_INTEGER;
    rule_type[r] =
        (rule.type == robotstxtbing::RuleType::allow) ? "allow" : "disallow";
    rule_value[r] = bytes_to_raws(rule.value_raw);
    rule_offset[r] = as_int(rule.value_offset);
    rule_length[r] = as_int(rule.value_length);
    rule_line[r] = as_int(rule.line);
    rule_status[r] = rule_status_name(rule.status);
  }

  const R_xlen_t n_other = static_cast<R_xlen_t>(inv.other_lines.size());
  cpp11::writable::strings other_kind(n_other);
  cpp11::writable::list other_name(n_other);
  cpp11::writable::list other_value(n_other);
  cpp11::writable::integers other_line(n_other);
  for (R_xlen_t o = 0; o < n_other; ++o) {
    const robotstxtbing::InventoryOtherLine& other = inv.other_lines[o];
    other_kind[o] = other_kind_name(other.kind);
    other_name[o] = bytes_to_raws(other.name_raw);
    other_value[o] = bytes_to_raws(other.value_raw);
    other_line[o] = as_int(other.line);
  }

  const R_xlen_t n_diag = static_cast<R_xlen_t>(parsed.diagnostics.size());
  cpp11::writable::integers diag_line(n_diag);
  cpp11::writable::strings diag_code(n_diag);
  for (R_xlen_t d = 0; d < n_diag; ++d) {
    diag_line[d] = as_int(parsed.diagnostics[d].location.line);
    diag_code[d] = diagnostic_code_name(parsed.diagnostics[d].code);
  }

  // The groups each token's selection uses, by start line, as
  // PrepareToken reports them (never re-derived from `key`). NULL where the
  // token is not evaluated (outside the grammar). A token another profile reads
  // selects groups this inventory may not hold, so it is an error.
  const R_xlen_t n_tokens = tokens.size();
  cpp11::writable::list selected(n_tokens);
  for (R_xlen_t t = 0; t < n_tokens; ++t) {
    const std::string token(tokens[t]);
    const robotstxtbing::TokenEvaluator evaluator = policy.PrepareToken(token);
    const robotstxtbing::TokenSelection* selection = evaluator.selection();
    if (selection == nullptr) {
      continue;
    }
    if (selection->profile != profile) {
      cpp11::stop("token `%s` has another reading of the body than the one "
                  "asked for", token.c_str());
    }
    const R_xlen_t n_used = static_cast<R_xlen_t>(selection->groups.size());
    cpp11::writable::integers used(n_used);
    for (R_xlen_t u = 0; u < n_used; ++u) {
      used[u] = as_int(selection->groups[u].start_line);
    }
    selected[t] = used;
  }

  return cpp11::writable::list({
      "parse_status"_nm = status,
      "groups"_nm = cpp11::writable::list({
          "group_id"_nm = group_id, "line"_nm = group_line,
          "group_key"_nm = group_key, "group_agents"_nm = group_agents,
          "agent_lines"_nm = agent_lines}),
      "rules"_nm = cpp11::writable::list({
          "group_id"_nm = rule_group, "type"_nm = rule_type,
          "value_raw"_nm = rule_value, "value_offset"_nm = rule_offset,
          "value_length"_nm = rule_length, "line"_nm = rule_line,
          "rule_status"_nm = rule_status}),
      "other_lines"_nm = cpp11::writable::list({
          "type"_nm = other_kind, "name_raw"_nm = other_name,
          "value_raw"_nm = other_value, "line"_nm = other_line}),
      "diagnostics"_nm = cpp11::writable::list({
          "line"_nm = diag_line, "code"_nm = diag_code}),
      "selected"_nm = selected,
  });
}

}  // namespace

// The parse inventory (robotstxtbing/inventory.h) of each DISTINCT body, parsed
// exactly once (ROBO-clmquwuo), as the crawler `reading` names reads it
// (Policy::inventory(SelectionProfile), ROBO-tteivedo): "bingbot" and
// "adidxbot" obey misspelled field names, "canonical" none. Every column below
// is of that one reading, so each start line in `selected` is in `groups`; a
// token of another reading is an error. Per body: the native
// `parse_status`; and, when the body parsed, its `groups` (1-based
// `group_id`, `line` = start line, the escaped `group_key`, the raw
// `group_agents` and their `agent_lines`), `rules` (1-based `group_id`, NA
// for an orphan; raw `value_raw` with its 0-based `value_offset` and
// `value_length`; `line`; `rule_status`), `other_lines` (`type` = the line's
// kind, raw `name_raw` and `value_raw`, `line`), the parse `diagnostics`
// (`line`, `code`, the DiagnosticCode names) and, per token in `tokens`, the
// start lines of the groups its selection uses (`selected`).
// A body over a parse limit has no Policy, so only `parse_status`. It changes
// no evaluation: robotstxtr_bing_eval_batch_() is untouched.
[[cpp11::register]]
cpp11::list robotstxtr_bing_inventory_(cpp11::list bodies,
                                       cpp11::strings tokens,
                                       std::string reading) {
  const robotstxtbing::SelectionProfile profile = reading_profile(reading);
  const R_xlen_t n_bodies = bodies.size();
  cpp11::writable::list out(n_bodies);
  for (R_xlen_t b = 0; b < n_bodies; ++b) {
    const std::string bytes = raw_sexp_to_bytes(bodies[b]);
    const robotstxtbing::ParseResult parsed =
        robotstxtbing::Policy::Parse(std::string_view(bytes));
    out[b] = inventory_of(parsed, tokens, profile);
  }
  return out;
}

// Return the compile-time contract identity baked into the vendored library by
// the src/Makevars -D macros (spec section 5/14). This reads the static
// ContractInfo from the vendored version.cpp so a test can prove the frozen
// release values (not the development placeholders) were compiled in. The public
// identity is single-sourced in R (BI5); this accessor is the native ground truth
// that reconciliation checks against.
[[cpp11::register]]
cpp11::writable::strings robotstxtr_bing_contract_info_() {
  const robotstxtbing::ContractInfo& info = robotstxtbing::contract_info();
  auto sv = [](std::string_view v) {
    return cpp11::r_string(
        Rf_mkCharLenCE(v.data(), static_cast<int>(v.size()), CE_UTF8));
  };
  using namespace cpp11::literals;
  cpp11::writable::strings out({
      "library_version"_nm = sv(info.library_version),
      "contract_id"_nm = sv(info.contract_id),
      "contract_revision"_nm = sv(info.contract_revision),
      "parser_revision"_nm = sv(info.parser_revision),
      "bingbot_profile_revision"_nm = sv(info.bingbot_profile_revision),
      "adidxbot_profile_revision"_nm = sv(info.adidxbot_profile_revision),
      "release_manifest_sha256"_nm = sv(info.release_manifest_sha256),
  });
  return out;
}
