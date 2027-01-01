#include "robotstxtbing/policy.h"

#include <algorithm>
#include <cstddef>
#include <memory>
#include <optional>
#include <string>
#include <string_view>
#include <utility>
#include <vector>

#include "robotstxtbing/inventory.h"
#include "robotstxtbing/limits.h"
#include "robotstxtbing/metadata.h"
#include "robotstxtbing/result.h"

#include "access_grouping.h"
#include "candidate_rules.h"
#include "diagnostic_mapping.h"
#include "matcher.h"
#include "metadata_extraction.h"
#include "parser.h"
#include "selection.h"
#include "winner.h"

namespace robotstxtbing {
namespace {

// Maps the internal parser status onto its same-named public parse status. The
// switch is exhaustive with no default so that adding a ParserStatus fails to
// compile here rather than silently relying on enum declaration order; the
// terminal return is unreachable and only satisfies -Wreturn-type.
ParseStatus public_status(detail::ParserStatus status) noexcept {
  switch (status) {
    case detail::ParserStatus::parsed:
      return ParseStatus::parsed;
    case detail::ParserStatus::body_limit_exceeded:
      return ParseStatus::body_limit_exceeded;
    case detail::ParserStatus::line_length_limit_exceeded:
      return ParseStatus::line_length_limit_exceeded;
    case detail::ParserStatus::record_limit_exceeded:
      return ParseStatus::record_limit_exceeded;
    case detail::ParserStatus::rule_limit_exceeded:
      return ParseStatus::rule_limit_exceeded;
  }
  return ParseStatus::parsed;
}

// Locale-independent ASCII case-fold equality (spec 8, 12). Compares `token`
// against a lowercase reference spelling one byte at a time, folding only the
// ASCII letters A-Z on the input side; length must match exactly, so no affix
// or partial ever compares equal. Deliberately avoids std::tolower to stay
// locale-independent and byte-pure.
bool ascii_case_equals(std::string_view token, std::string_view lowercase_ref) {
  if (token.size() != lowercase_ref.size()) {
    return false;
  }
  for (std::size_t i = 0; i < token.size(); ++i) {
    unsigned char byte = static_cast<unsigned char>(token[i]);
    if (byte >= 'A' && byte <= 'Z') {
      byte = static_cast<unsigned char>(byte - 'A' + 'a');
    }
    if (byte != static_cast<unsigned char>(lowercase_ref[i])) {
      return false;
    }
  }
  return true;
}

// Resolves a caller product token to a supported public profile (spec 12).
// Version 0.1 supports exactly the complete tokens `bingbot` and `adidxbot`;
// anything else -- empty, affixed, historical, partial, or whitespace-bearing
// -- is unsupported. No aliases are recognized.
// This still holds for Policy::Evaluate. Since 2026-11-29 (maintainer decision
// A, 2026-11-28; BING-qbleilcu) Policy::EvaluateToken also accepts every other
// RFC 9309 product token, in the generic mode (is_rfc9309_product_token below);
// that mode is neither an alias nor a cross-profile fallback.
std::optional<SelectionProfile> supported_profile(
    std::string_view product_token) {
  if (ascii_case_equals(product_token, "bingbot")) {
    return SelectionProfile::bingbot_profile;
  }
  if (ascii_case_equals(product_token, "adidxbot")) {
    return SelectionProfile::adidxbot_profile;
  }
  return std::nullopt;
}

// The selection table of a profile (spec 8); `product_token` is read only by
// the generic one.
detail::GroupSelectionProfile group_selection_profile(
    SelectionProfile profile, std::string_view product_token) noexcept {
  switch (profile) {
    case SelectionProfile::bingbot_profile:
      return detail::bingbot_group_selection_profile();
    case SelectionProfile::adidxbot_profile:
      return detail::adidxbot_group_selection_profile();
    case SelectionProfile::generic_token:
      break;
  }
  return detail::generic_group_selection_profile(product_token);
}

// RFC 9309 section 2.2.1's product-token grammar, 1*(ALPHA / "-" / "_"):
// non-empty, and every byte an ASCII letter, `-` or `_` (BING-qbleilcu). Any
// other byte -- a digit, `/`, `*`, a space, NUL, a non-ASCII or invalid UTF-8
// byte -- fails. Byte-pure and locale-free.
bool is_rfc9309_product_token(std::string_view product_token) {
  if (product_token.empty()) {
    return false;
  }
  for (const char raw : product_token) {
    const unsigned char byte = static_cast<unsigned char>(raw);
    const bool alpha =
        (byte >= 'A' && byte <= 'Z') || (byte >= 'a' && byte <= 'z');
    if (!alpha && byte != '-' && byte != '_') {
      return false;
    }
  }
  return true;
}

// Validates request-target shape (spec 13): valid iff nonempty, first byte is
// `/`, and it contains no `#` fragment delimiter. Byte-transparent -- no
// percent-decoding, normalization, case-folding, dot-segment resolution, query
// stripping, or URL parsing. Absolute-form URLs fail the leading-slash test.
bool is_valid_request_target_shape(std::string_view request_target) {
  if (request_target.empty() || request_target.front() != '/') {
    return false;
  }
  return request_target.find('#') == std::string_view::npos;
}

// The status a request target gets before any matching (spec 13 steps 2-3),
// or nothing when it is valid: shape first, then size.
std::optional<EvaluationStatus> request_target_refusal(
    std::string_view request_target) {
  // 2. Request target must be shaped as a valid origin-form target.
  if (!is_valid_request_target_shape(request_target)) {
    return EvaluationStatus::invalid_request_target;
  }
  // 3. A shape-valid target must still be within the size limit.
  if (request_target.size() > kMaxRequestTargetBytes) {
    return EvaluationStatus::request_target_limit_exceeded;
  }
  return std::nullopt;
}

// The winner among `rules`, compiled or not, against one request target, under a
// fresh per-call work budget. The last step of every evaluation.
template <typename Rule>
EvaluationResult decide_with_rules(const std::vector<Rule>& rules,
                                   std::string_view request_target) {
  detail::WorkBudget budget(kMaxMatcherWorkUnits);
  const detail::WinnerOutcome outcome =
      detail::decide_winner(rules, request_target, budget);
  if (outcome.status == detail::WinnerStatus::work_limit_exceeded) {
    return EvaluationResult{EvaluationStatus::work_limit_exceeded,
                            std::nullopt};
  }
  return EvaluationResult{EvaluationStatus::evaluated, outcome.decision};
}

// The rules of `profile` in document order, shared by Evaluate, EvaluateToken and
// PrepareToken so that they cannot drift: the profile's candidate access records
// without the inert ones (U5). `selection` receives the selection they came from.
std::vector<detail::MatchableRule> profile_rules(
    const detail::AccessGroupingIr& ir, SelectionProfile profile,
    std::string_view product_token, detail::CandidateSelection& selection) {
  selection = detail::select_candidate_group(
      group_selection_profile(profile, product_token), ir);
  return detail::build_matchable_rules(
      ir, selection.records,
      profile == SelectionProfile::generic_token
          ? detail::IndexAllow::as_written
          : detail::IndexAllow::opens_directory);
}

SelectionTier public_tier(detail::CandidateTier tier) noexcept {
  switch (tier) {
    case detail::CandidateTier::exact:
      return SelectionTier::named;
    case detail::CandidateTier::wildcard:
      return SelectionTier::wildcard;
    case detail::CandidateTier::none:
      return SelectionTier::none;
  }
  return SelectionTier::none;
}

// Maps the internal selection onto the public one: record and group indices
// become 1-based physical lines.
TokenSelection public_selection(const detail::AccessGroupingIr& ir,
                                SelectionProfile profile,
                                const detail::CandidateSelection& selection) {
  TokenSelection out{profile, public_tier(selection.tier), {}};
  out.groups.reserve(selection.groups.size());
  for (const detail::CandidateGroup& group : selection.groups) {
    const detail::AccessGroup& source = ir.groups[group.group_index];
    SelectedGroup selected{
        ir.records[source.agent_record_indices.front()].source.line, {}};
    selected.qualifying_user_agent_lines.reserve(
        group.qualifying_agent_record_indices.size());
    for (const std::size_t record_index :
         group.qualifying_agent_record_indices) {
      selected.qualifying_user_agent_lines.push_back(
          ir.records[record_index].source.line);
    }
    out.groups.push_back(std::move(selected));
  }
  return out;
}

// The parse inventory (BING-wkcgovqr), read off a retained IR: no new parse
// and no grouping decision of its own, so it groups exactly as selection does.
// Every value is copied into owned storage.

// A selection key: the whole value, ASCII A-Z folded, every other byte kept.
void fold_agent_key(std::string_view value, std::string& key) {
  key.assign(value.data(), value.size());
  for (char& byte : key) {
    const unsigned char value_byte = static_cast<unsigned char>(byte);
    if (value_byte >= 'A' && value_byte <= 'Z') {
      byte = static_cast<char>(value_byte - 'A' + 'a');
    }
  }
}

InventoryRuleStatus inventory_rule_status(
    const detail::AccessRecordReference& access,
    const detail::ClassifiedRecord& record) noexcept {
  if (access.value_status == detail::AccessValueStatus::empty) {
    return InventoryRuleStatus::empty;
  }
  if (detail::is_inert_access_record(record)) {
    return InventoryRuleStatus::inert_member;
  }
  if (access.value_status == detail::AccessValueStatus::missing_leading_slash) {
    return InventoryRuleStatus::missing_leading_slash;
  }
  return InventoryRuleStatus::matchable;
}

// The kind of a non-blank record that is neither a group's User-agent line
// nor an access rule, or nothing for a record the inventory lists elsewhere
// (or not at all: a blank or comment-only line). A line the lexer does not
// classify as a directive -- no colon, an empty name, a non-ASCII name -- is
// `unknown`.
std::optional<OtherLineKind> other_line_kind(
    const detail::ClassifiedRecord& record) noexcept {
  switch (record.status) {
    case detail::LexicalStatus::blank:
      return std::nullopt;
    case detail::LexicalStatus::missing_colon:
    case detail::LexicalStatus::empty_name:
    case detail::LexicalStatus::non_ascii_name:
      return OtherLineKind::unknown;
    case detail::LexicalStatus::directive:
      break;
  }
  switch (record.directive) {
    case detail::DirectiveName::user_agent:
      // A nonempty one is a group's agent; an empty one belongs to no group.
      if (record.value.empty()) {
        return OtherLineKind::user_agent;
      }
      return std::nullopt;
    case detail::DirectiveName::sitemap:
      return OtherLineKind::sitemap;
    case detail::DirectiveName::crawl_delay:
      return OtherLineKind::crawl_delay;
    case detail::DirectiveName::unknown:
      return OtherLineKind::unknown;
    case detail::DirectiveName::none:
    case detail::DirectiveName::allow:
    case detail::DirectiveName::disallow:
      return std::nullopt;
  }
  return std::nullopt;
}

// Built on every Parse, and again for a profile with its own reading, so it
// writes each element in place: every list is sized once and no element is
// built and then moved.
ParseInventory build_inventory(const detail::AccessGroupingIr& ir) {
  ParseInventory inventory;

  inventory.groups.resize(ir.groups.size());
  for (std::size_t g = 0; g < ir.groups.size(); ++g) {
    const detail::AccessGroup& group = ir.groups[g];
    InventoryGroup& out = inventory.groups[g];
    out.id = group.group_index;
    const std::size_t agent_count = group.agent_record_indices.size();
    out.agents.resize(agent_count);
    out.key.resize(agent_count);
    for (std::size_t a = 0; a < agent_count; ++a) {
      const detail::ClassifiedRecord& record =
          ir.records[group.agent_record_indices[a]];
      out.agents[a].value_raw.assign(record.value.data(), record.value.size());
      out.agents[a].line = record.source.line;
      fold_agent_key(record.value, out.key[a]);
    }
    if (agent_count > 1) {
      std::sort(out.key.begin(), out.key.end());
      out.key.erase(std::unique(out.key.begin(), out.key.end()), out.key.end());
    }
    // The grouping IR opens a group only on a nonempty User-agent record.
    out.start_line = out.agents.front().line;
  }

  inventory.rules.resize(ir.access_records.size());
  for (std::size_t r = 0; r < ir.access_records.size(); ++r) {
    const detail::AccessRecordReference& access = ir.access_records[r];
    const detail::ClassifiedRecord& record = ir.records[access.record_index];
    InventoryRule& out = inventory.rules[r];
    out.group_id = access.group_index;
    out.type = record.directive == detail::DirectiveName::allow
                   ? RuleType::allow
                   : RuleType::disallow;
    out.value_raw.assign(record.value.data(), record.value.size());
    out.value_offset = record.value_span.begin.byte_offset;
    out.value_length = record.value_span.byte_length;
    out.line = record.source.line;
    out.status = inventory_rule_status(access, record);
    out.orphan = access.attachment == detail::AccessAttachment::orphan;
  }

  std::size_t other_count = 0;
  for (const detail::ClassifiedRecord& record : ir.records) {
    if (other_line_kind(record).has_value()) {
      ++other_count;
    }
  }
  inventory.other_lines.resize(other_count);
  std::size_t o = 0;
  for (const detail::ClassifiedRecord& record : ir.records) {
    if (const std::optional<OtherLineKind> kind = other_line_kind(record)) {
      InventoryOtherLine& out = inventory.other_lines[o++];
      out.kind = *kind;
      // A colon-less line's lexer name is the whole trimmed line; its value
      // is empty.
      out.name_raw.assign(record.name.data(), record.name.size());
      out.value_raw.assign(record.value.data(), record.value.size());
      out.line = record.source.line;
    }
  }
  return inventory;
}

// One reading of a body: its grouped records and the inventory of them.
struct Reading {
  detail::AccessGroupingIr ir;
  ParseInventory inventory;
};

Reading make_reading(detail::AccessGroupingIr ir) {
  ParseInventory inventory = build_inventory(ir);
  return {std::move(ir), std::move(inventory)};
}

// The profile's own reading, or nothing when the body holds no line it can read
// differently (BING-rmlmuqxr).
std::optional<Reading> make_profile_reading(
    const detail::AccessGroupingIr& canonical,
    const detail::ProfileReadingRules& rules) {
  std::optional<detail::AccessGroupingIr> ir =
      detail::build_profile_ir(canonical, rules);
  if (!ir.has_value()) {
    return std::nullopt;
  }
  return make_reading(std::move(*ir));
}

}  // namespace

// Immutable owned storage. Populated once for a parsed body and never mutated
// afterward, so every copy shares a single const instance and the references
// returned by the metadata and inventory accessors stay valid until the owning
// Policy is destroyed or assigned (spec 6.2).
//
// `body` is an OWNED copy of the parsed bytes and each reading's `ir` is a
// retained access-grouping IR built over THAT owned copy. Every
// ClassifiedRecord in an `ir` holds std::string_view into `body` (via
// source.payload), so `body` must outlive the Impl and must never be moved or
// reassigned once an `ir` is built.
// Because Impl is held by shared_ptr<const Impl> and never mutated after
// construction, its address -- and thus the inline bytes of a small-string-
// optimized `body` -- stays stable for the Policy's lifetime, keeping every
// retained view valid (spec 6.2). Evaluate and EvaluateToken read the readings
// const-only, seeding a fresh local WorkBudget per call, so concurrent calls to
// either, in any mix, are data-race free.
//
// `canonical` knows the correctly spelled field names only; the metadata and
// the generic token mode always use it. `bingbot` and `adidxbot` are present
// only when the body holds a line that profile can read differently: an observed
// name it accepts (spec 9.2.4; BING-rmlmuqxr) or, for Bingbot, a bare
// `User-agent:` (spec 9.3 rule 3a). Any other body is grouped once.
struct Policy::Impl {
  std::string body;
  Reading canonical;
  std::optional<Reading> bingbot;
  std::optional<Reading> adidxbot;
  std::vector<SitemapEntry> sitemaps;
  std::vector<CrawlDelayEntry> crawl_delays;

  const Reading& reading(SelectionProfile profile) const noexcept {
    if (profile == SelectionProfile::bingbot_profile && bingbot.has_value()) {
      return *bingbot;
    }
    if (profile == SelectionProfile::adidxbot_profile && adidxbot.has_value()) {
      return *adidxbot;
    }
    return canonical;
  }
};

Policy::Policy(std::shared_ptr<const Impl> impl) noexcept
    : impl_(std::move(impl)) {}

Policy::Policy(const Policy&) noexcept = default;
// Moves copy the shared handle, so a moved-from Policy keeps its value and
// stays fully usable (spec 6.2 amendment, BING-vqhmiddi).
Policy::Policy(Policy&& other) noexcept : impl_(other.impl_) {}
Policy& Policy::operator=(const Policy&) noexcept = default;
Policy& Policy::operator=(Policy&& other) noexcept {
  impl_ = other.impl_;
  return *this;
}
Policy::~Policy() = default;

ParseResult Policy::Parse(std::string_view body) {
  // Own the parsed bytes FIRST, inside the heap Impl, then parse THAT owned copy
  // so every retained ClassifiedRecord view points into impl->body (which
  // outlives the Policy) rather than into the caller's transient `body`. A
  // single parse feeds status, diagnostics, metadata, and the retained IR from
  // identical bytes; the owned copy is only wasted on the rare limit-exceeded
  // error paths, where no Policy is produced. Diagnostics carry byte offsets
  // (not views), so they remain valid once this function returns.
  auto impl = std::make_shared<Impl>();
  impl->body.assign(body.data(), body.size());
  detail::ParserResult parsed = detail::parse_to_ir(impl->body);

  ParseResult result;
  result.status = public_status(parsed.status);
  result.diagnostics = detail::make_diagnostics(parsed.diagnostics);

  // All-or-nothing (spec 6.2): a policy is present only for a fully parsed
  // body. Every limit status yields no policy; the single terminal limit
  // diagnostic is already carried in the seeds, so no partial policy is ever
  // exposed. On the parsed path, MOVE the IR into the Impl -- its vectors move
  // but the string_views keep pointing into impl->body, which is never moved or
  // reassigned after this point. The metadata extractors deep-copy every value
  // into owned storage, so the metadata accessors stay valid independently.
  if (parsed.status == detail::ParserStatus::parsed) {
    impl->canonical = make_reading(std::move(*parsed.ir));
    const detail::AccessGroupingIr& ir = impl->canonical.ir;
    impl->bingbot = make_profile_reading(ir, detail::kBingbotReadingRules);
    impl->adidxbot = make_profile_reading(ir, detail::kAdidxbotReadingRules);
    impl->sitemaps = detail::extract_sitemaps(ir);
    impl->crawl_delays = detail::extract_crawl_delays(ir);
    result.policy = Policy(std::move(impl));
  }

  return result;
}

EvaluationResult Policy::Evaluate(std::string_view product_token,
                                  std::string_view request_target) const {
  // Fixed validation precedence (spec 13): resolve product_token, validate
  // target shape, then check target size, returning on the first failure. Any
  // non-evaluated status carries an absent decision (spec 6.3) -- never a
  // fabricated verdict and never a silent default allow. The ordering makes an
  // unsupported profile win over a simultaneously invalid target, and an
  // invalid target win over its size.

  // 1. Product token must resolve to a supported public profile.
  const std::optional<SelectionProfile> profile =
      supported_profile(product_token);
  if (!profile.has_value()) {
    return EvaluationResult{EvaluationStatus::unsupported_profile,
                            std::nullopt};
  }

  // 2-3. Request target shape, then size.
  if (const std::optional<EvaluationStatus> refusal =
          request_target_refusal(request_target)) {
    return EvaluationResult{*refusal, std::nullopt};
  }

  // 4. All inputs valid: compute the real decision by composing the accepted
  // units over the retained access-grouping IR. Map the already-validated token
  // to its frozen §8 selection profile (bingbot has a `*` fallback, adidxbot --
  // the only other supported token -- does not), take the U1 candidate access
  // records, drop the inert ones with U5, and run the U4 winner against the
  // request target under a fresh per-call work budget. Reads of the profile's
  // reading are const and the budget is local, so concurrent Evaluate is
  // data-race free.
  detail::CandidateSelection selection;
  return decide_with_rules(profile_rules(impl_->reading(*profile).ir, *profile,
                                         product_token, selection),
                           request_target);
}

TokenEvaluationResult Policy::EvaluateToken(
    std::string_view product_token, std::string_view request_target) const {
  // The generic token mode (BING-qbleilcu; maintainer decision A, 2026-11-28).
  // Evaluate's fixed precedence (spec 13), with a wider step 1: a token outside
  // RFC 9309's grammar is refused; a recorded token (bingbot, adidxbot, ASCII
  // case-folded) resolves to its frozen profile and gets exactly Evaluate's
  // result; any other in-grammar token resolves to the generic profile,
  // exact_else_wildcard on the whole folded token (project_behavior). Every
  // non-evaluated status carries neither a decision nor a selection.

  // 1. Product token: the grammar screen, then the profile.
  if (!is_rfc9309_product_token(product_token)) {
    return TokenEvaluationResult{EvaluationStatus::unsupported_profile,
                                 std::nullopt, std::nullopt};
  }
  const SelectionProfile profile =
      supported_profile(product_token).value_or(SelectionProfile::generic_token);

  // 2-3. Request target shape, then size.
  if (const std::optional<EvaluationStatus> refusal =
          request_target_refusal(request_target)) {
    return TokenEvaluationResult{*refusal, std::nullopt, std::nullopt};
  }

  // 4. The shared selection, inert drop and winner.
  const detail::AccessGroupingIr& ir = impl_->reading(profile).ir;
  detail::CandidateSelection selection;
  const EvaluationResult evaluation = decide_with_rules(
      profile_rules(ir, profile, product_token, selection), request_target);
  if (evaluation.status != EvaluationStatus::evaluated) {
    return TokenEvaluationResult{evaluation.status, std::nullopt, std::nullopt};
  }
  return TokenEvaluationResult{
      evaluation.status, evaluation.decision,
      public_selection(ir, profile, selection)};
}

// Immutable, as Policy::Impl. The rules hold views into the body that `policy`,
// the Policy::Impl they came from, owns. `selection` is absent iff the token is
// outside RFC 9309's grammar.
struct TokenEvaluator::Impl {
  std::shared_ptr<const void> policy;
  std::vector<detail::CompiledRule> rules;
  std::optional<TokenSelection> selection;
};

TokenEvaluator::TokenEvaluator(std::shared_ptr<const Impl> impl) noexcept
    : impl_(std::move(impl)) {}

TokenEvaluator::TokenEvaluator(const TokenEvaluator&) noexcept = default;
TokenEvaluator::TokenEvaluator(TokenEvaluator&& other) noexcept
    : impl_(other.impl_) {}
TokenEvaluator& TokenEvaluator::operator=(const TokenEvaluator&) noexcept =
    default;
TokenEvaluator& TokenEvaluator::operator=(TokenEvaluator&& other) noexcept {
  impl_ = other.impl_;
  return *this;
}
TokenEvaluator::~TokenEvaluator() = default;

TokenEvaluator Policy::PrepareToken(std::string_view product_token) const {
  auto prepared = std::make_shared<TokenEvaluator::Impl>();
  if (is_rfc9309_product_token(product_token)) {
    const SelectionProfile profile = supported_profile(product_token)
                                         .value_or(SelectionProfile::generic_token);
    const detail::AccessGroupingIr& ir = impl_->reading(profile).ir;
    detail::CandidateSelection selection;
    prepared->policy = impl_;
    prepared->rules = detail::compile_rules(
        profile_rules(ir, profile, product_token, selection));
    prepared->selection = public_selection(ir, profile, selection);
  }
  return TokenEvaluator(std::move(prepared));
}

EvaluationResult TokenEvaluator::Evaluate(
    std::string_view request_target) const {
  // EvaluateToken's precedence (spec 13): the token, the target, the winner.
  if (!impl_->selection.has_value()) {
    return EvaluationResult{EvaluationStatus::unsupported_profile,
                            std::nullopt};
  }
  if (const std::optional<EvaluationStatus> refusal =
          request_target_refusal(request_target)) {
    return EvaluationResult{*refusal, std::nullopt};
  }
  return decide_with_rules(impl_->rules, request_target);
}

const TokenSelection* TokenEvaluator::selection() const noexcept {
  return impl_->selection.has_value() ? &*impl_->selection : nullptr;
}

const std::vector<SitemapEntry>& Policy::sitemaps() const noexcept {
  return impl_->sitemaps;
}

const std::vector<CrawlDelayEntry>& Policy::crawl_delays() const noexcept {
  return impl_->crawl_delays;
}

const ParseInventory& Policy::inventory() const noexcept {
  return impl_->canonical.inventory;
}

const ParseInventory& Policy::inventory(
    SelectionProfile profile) const noexcept {
  return impl_->reading(profile).inventory;
}

}  // namespace robotstxtbing
