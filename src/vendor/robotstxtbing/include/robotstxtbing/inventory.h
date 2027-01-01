#ifndef ROBOTSTXTBING_INVENTORY_H_
#define ROBOTSTXTBING_INVENTORY_H_

#include <cstddef>
#include <optional>
#include <string>
#include <vector>

#include "robotstxtbing/result.h"

namespace robotstxtbing {

// The parse inventory (BING-wkcgovqr): what THIS library parsed from a body --
// its groups, its access rules and its non-access lines -- read through
// Policy::inventory(). It is the library's own parse (project behavior), not a
// Bing claim, and it changes no evaluation result.
//
// Line numbering is the parser's (spec 9.1 and its 2026-12-03 amendment):
// lines are 1-based and byte offsets 0-based, counted over the body exactly as
// passed to Policy::Parse. A lone CR, a lone LF and CR LF each end a line, so
// CR CR LF is two line ends with an empty line between them. An empty body has
// zero lines and a terminal line ending makes no extra line. A UTF-8 BOM is
// never stripped: it stays in line 1's payload, so `<BOM>User-agent: x` is not
// a User-agent line (its field name is non-ASCII) and starts no group; it is an
// `unknown` other line.
//
// Every value is raw bytes, copied: the field value with ASCII space and tab
// trimmed from both ends and cut before the first `#`. Nothing is decoded,
// unescaped or normalized; NUL, invalid UTF-8 and non-ASCII bytes are kept.
//
// The parse diagnostics, with their lines, are ParseResult::diagnostics (spec
// 12); Sitemap and Crawl-delay values, parsed, are Policy::sitemaps() and
// Policy::crawl_delays() (spec 11). The inventory does not copy them. A body
// over a parse limit gets no Policy (spec 6.2), so it has no inventory.
//
// The bingbot and adidxbot profiles obey the exact spelling and colon-less
// exceptions in spec 9.2.4 (BING-mfliihud).
// Policy::inventory() obeys none: such a line is an `unknown` other line in it.
// Policy::inventory(SelectionProfile) is the body as that profile reads it: a
// `Disalow: /x` line it obeys is a Disallow rule, and a `User agent: x` line it
// obeys is a group's User-agent line. A `Disallow /a:/b` line is a Disallow rule with
// the value `/b`. For bingbot, an `AllowAITraining: /x` line
// is an Allow rule, and a bare `User-agent:` line directly below a rule with a
// value ends a group whose names are all `*`: the rules below it are orphans
// until the next name (spec 9.3 rule 3a).

// One User-agent line of a group.
struct InventoryAgent {
  std::string value_raw;
  std::size_t line;
};

// One group, as this library groups User-agent lines (spec 9.3, including
// rule 2a's sealed runs). An empty-valued User-agent line belongs to no group;
// it is listed in `other_lines`.
//
// `id` is the group's 0-based position in ParseInventory::groups.
// `agents` are its User-agent lines in physical order, duplicates kept.
// `key` is the group's agent keys, sorted bytewise (unsigned byte order, as
// std::string compares) and deduplicated: each key is a whole User-agent value
// with ASCII A-Z folded to a-z and every other byte kept, so `*` stays the
// literal `*`. That is the comparison selection makes (spec 8), in two tiers.
// Named tier: in the generic token mode, a token names the group iff its folded
// spelling equals one key; no product-token cut or prefix is applied. The
// bingbot and adidxbot profiles also name a group whose key is their name
// followed by a dot or an ASCII digit and anything after it (spec 8 amendment
// of 2026-12-26), and the bingbot profile one whose key is `bingbot` followed
// by `/`, SP or `*` and anything after it (amendment of 2026-12-05): a
// `bingbot/2.0` group keeps the key `bingbot/2.0`, not `bingbot`. Callers
// should take that membership per token from Policy::EvaluateToken
// (TokenSelection::groups) rather than re-derive it from the key, so a later
// profile revision cannot leave them behind.
// Wildcard tier: a `*` key makes
// the group a fallback candidate, used only when no group is named and only
// by a profile with a wildcard fallback (bingbot and the generic token mode
// have one; adidxbot does not, so a `*` group never applies to it).
// `start_line` is the line of its first User-agent line, the same value as
// SelectedGroup::start_line when a selection uses the group.
struct InventoryGroup {
  std::size_t id;
  std::vector<InventoryAgent> agents;
  std::vector<std::string> key;
  std::size_t start_line;
};

// What the evaluator does with a rule's value (spec 10 and 17). A rule is a
// match candidate iff its status is `matchable` or `missing_leading_slash`
// and it is not an orphan; every other rule is never matched. A candidate's
// `value_raw` is compiled as a pattern: `*` matches any byte run, a final `$`
// anchors the end, and every other byte matches itself, with one rewrite:
// the two hex digits of each `%HH` in the pattern are upper-cased before the
// bytewise compare, and the request target's are left as given (spec 10), so
// `/%2e` matches `/%2E` and not `/%2e`. Nothing is decoded. `value_raw`
// itself stays the raw bytes. The first status that applies wins, in the order
// empty, inert_member, missing_leading_slash, matchable.
enum class InventoryRuleStatus {
  matchable,              // starts with `/`: a candidate
  empty,                  // empty value: inert, dropped before matching
  inert_member,           // holds a measured inert-set member: dropped
  missing_leading_slash,  // nonempty, no leading `/`: a candidate, with no
                          // leading `/` implied (`*x` matches `/ax`)
};

// One Allow or Disallow line, in physical order. None is left out: orphan,
// empty and inert rules are all listed.
//
// `group_id` is the InventoryGroup::id it belongs to, absent iff `orphan`
// (a rule before the first group, or below a line that ended one).
// `value_raw` equals RuleMatch::value when the evaluator reports this rule, so
// (line, type, value_raw) joins a matched rule to its row in the inventory of
// the profile that decided (TokenSelection::profile). Policy::inventory() has
// no rule row for a misspelled or colon-less access record.
// `value_offset` and `value_length` locate `value_raw` in the body: 0-based
// byte offset and byte length. An empty value has length 0 at the offset where
// the value was expected.
struct InventoryRule {
  std::optional<std::size_t> group_id;
  RuleType type;
  std::string value_raw;
  std::size_t value_offset;
  std::size_t value_length;
  std::size_t line;
  InventoryRuleStatus status;
  bool orphan;
};

// The field name of a non-access line.
enum class OtherLineKind {
  user_agent,   // an empty-valued User-agent line, which starts no group (it may
                // end one for bingbot: spec 9.3 rule 3a)
  sitemap,      // also in Policy::sitemaps()
  crawl_delay,  // also in Policy::crawl_delays()
  unknown,      // any other line: an unrecognized field name (Host,
                // Clean-param, Content-Signal...), an empty or non-ASCII
                // name, or no colon at all
};

// One line that is neither an access rule nor a group's User-agent line, in
// physical order. Every line with anything before its first `#` other than
// ASCII space and tab is either a rule, a group's User-agent line or one of
// these; only blank and comment-only lines are in no list. So every line that
// may end a stacked User-agent run (spec 9.3) or sits between a group's lines
// is listed somewhere; whether it ended a run is the groups' business.
// `name_raw` and `value_raw` are the line as the lexer splits it, both
// OWS-trimmed, case kept: the bytes before the first colon and after it, cut
// before the first `#`. An empty name gives an empty `name_raw`. A line with
// no colon before its `#` has the whole trimmed line as `name_raw` and an
// empty `value_raw`. ParseResult::diagnostics still reports the irregular
// ones.
struct InventoryOtherLine {
  OtherLineKind kind;
  std::string name_raw;
  std::string value_raw;
  std::size_t line;
};

// Each list is in physical order.
struct ParseInventory {
  std::vector<InventoryGroup> groups;
  std::vector<InventoryRule> rules;
  std::vector<InventoryOtherLine> other_lines;
};

}  // namespace robotstxtbing

#endif  // ROBOTSTXTBING_INVENTORY_H_
