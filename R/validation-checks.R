# The validator's group and rule checks: which there are, in which order their
# rows come, and the one runner that decides whether a check runs and how what
# it found is reported. A check itself only says what it found. The byte and
# encoding rows, the loop over each directive and the whole-file rows are in
# R/validation-stages.R.

# Every check, by identifier, in the order it runs and so reports. A plain
# list that no document changes. An entry holds:
# - `codes`: every code its rows can have. One with `stop` can also give
#   `rule_check_stopped`.
# - `cut_skipped` or `cut_safe`, exactly one. A body cut at max_bytes
#   (ROBO-mgwiemtw) may go on past the cut with rules or User-agent lines that
#   change what a check finds. Such a check does not run there, and
#   `cut_skipped` is what it looks for, in the words the body_truncated row
#   names it by, one phrase or several (cut_skips_sentence()). `cut_safe` is
#   why any other check may run there.
# - `nul_sentence`: whether its messages end with the sentence that a file
#   holding a NUL is read as Google reads it (nul_reading_sentence()).
# - `severity`, `directive`: the value of each of its rows, where that never
#   varies. The runner fills it in, or the check itself does (check_rows()).
# - `stop`, for a check that has a work budget: its rule_check_stopped row's
#   `intro`, a function of slash_stop()'s counts, and `problem`, what a skipped
#   rule may have (slash_stop_counts()).
# To add a check, add its entry here and its call to
# run_group_rule_checks(), in the same place, and, if a cut body skips it, its
# identifier to validation_cut_order.
validation_checks <- list(
  cloudflare_managed_text = list(
    codes = "cloudflare_managed_text",
    cut_safe = "both marker lines stand before the cut",
    nul_sentence = FALSE, severity = "info"
  ),
  user_agent_cut = list(
    codes = "user_agent_cut",
    cut_safe = "it is about how one line's value is read",
    nul_sentence = FALSE, directive = "user-agent"
  ),
  directive_in_value = list(
    codes = "directive_in_value",
    cut_safe = paste("the second directive is on the line itself, and the",
                     "message allows for a cut"),
    nul_sentence = FALSE, severity = "warning"
  ),
  user_agent_near_miss = list(
    codes = "user_agent_near_miss",
    cut_safe = paste("it is about how one line's name is spelled, and the",
                     "message then says nothing of the group's effect"),
    # The message names each reader, and holds the sentence where it is
    # Google's.
    nul_sentence = FALSE, directive = "user-agent"
  ),
  user_agent_product_name = list(
    codes = "user_agent_product_name",
    cut_safe = paste("it is about one line's name, and the message says to",
                     "check the rest of the file first"),
    nul_sentence = FALSE, severity = "info", directive = "user-agent"
  ),
  ai_training = list(
    codes = c("ai_training_token_near_miss", "ai_training_token_stacked",
              "ai_training_group_extra_line", "ai_training_preference"),
    # A User-agent line past the cut could still join the last group.
    cut_safe = paste("it reports the lines before the cut, and the messages",
                     "say that rules past it are unread"),
    nul_sentence = TRUE
  ),
  user_agent_joined = list(
    codes = c("user_agent_joined_across_directive",
              "user_agent_joined_across_blank"),
    cut_safe = "no later line parts User-agent lines already joined",
    nul_sentence = TRUE, directive = "user-agent"
  ),
  user_agent_repeated_group = list(
    codes = "user_agent_repeated_group",
    cut_safe = "no later line undoes that a group names a crawler again",
    nul_sentence = TRUE, directive = "user-agent"
  ),
  user_agent_duplicate_in_group = list(
    codes = "user_agent_duplicate_in_group",
    cut_safe = "no later line undoes that a group names a crawler twice",
    nul_sentence = TRUE, severity = "info", directive = "user-agent"
  ),
  user_agent_groups_same_rules = list(
    codes = "user_agent_groups_same_rules",
    cut_skipped = "groups that could share one set of rules",
    nul_sentence = TRUE, severity = "info", directive = "user-agent"
  ),
  empty_disallow_with_full_block = list(
    codes = "empty_disallow_with_full_block",
    cut_skipped = "an empty Disallow beside a full block",
    nul_sentence = TRUE, severity = "warning", directive = "disallow"
  ),
  wildcard_inheritance = list(
    codes = c("wildcard_disallows_not_inherited",
              "allow_reopens_wildcard_disallow",
              "wildcard_rules_not_inherited"),
    cut_skipped = "`User-agent: *` rules a named group does not inherit",
    nul_sentence = TRUE, directive = "user-agent",
    stop = list(intro = wildcard_reopen_stop_intro,
                problem = "be reopened for that crawler")
  ),
  search_crawlers_blocked = list(
    codes = "search_crawlers_blocked",
    cut_skipped = "a search crawler that may crawl no page",
    # Each crawler is read by its own reader, and no file with a NUL is.
    nul_sentence = FALSE, severity = "info", directive = "disallow"
  ),
  ai_reader_groups = list(
    codes = c("named_group_not_obeyed", "wildcard_group_not_obeyed",
              "agent_family_partial"),
    cut_skipped = c("a named group its crawler does not obey",
                    "a `User-agent: *` group a crawler ignores",
                    "a vendor's robots.txt tokens named in part"),
    nul_sentence = TRUE, directive = "user-agent"
  ),
  ai_answers_blocked_training_open = list(
    codes = "ai_answers_blocked_training_open",
    cut_skipped = paste("an AI company whose crawler for answers is blocked",
                        "and whose training crawler is not"),
    nul_sentence = FALSE, severity = "info", directive = "disallow"
  ),
  query_slash_encoded = list(
    codes = "query_slash_encoded",
    cut_skipped =
      "a Disallow whose query holds a `/` Claude-User reads as `%2F`",
    nul_sentence = TRUE, severity = "warning", directive = "disallow"
  ),
  disallow_tied_by_allow = list(
    codes = "disallow_tied_by_allow",
    cut_safe = paste("later lines only add rules or groups, which do not",
                     "revive a tied Disallow"),
    nul_sentence = TRUE, severity = "warning", directive = "disallow"
  ),
  allow_for_some_readers = list(
    codes = c("disallow_tied_for_some", "allow_opens_for_some"),
    cut_skipped = paste("an Allow that opens a blocked path for some readers",
                        "only"),
    # The message names each reader's answer.
    nul_sentence = FALSE, severity = "warning",
    stop = list(intro = partial_allow_stop_intro,
                problem = "split the readers that way")
  ),
  duplicate_rule = list(
    codes = "duplicate_rule",
    cut_safe = "no later line gives the repeated rule an effect",
    nul_sentence = TRUE, severity = "info",
    # For disallow_tied_by_allow too (repeat_limit()).
    stop = list(intro = repeat_stop_intro,
                problem = "stand on a line without effect")
  ),
  rule_query_parameter_position = list(
    codes = "rule_query_parameter_position",
    cut_skipped = paste("a query parameter rule that misses the parameter in",
                        "a later position"),
    nul_sentence = TRUE, severity = "info"
  ),
  rule_query_crawl_not_index = list(
    codes = "rule_query_crawl_not_index",
    # An Allow past the cut that would tie the Disallow is not seen.
    cut_safe = "it is one note, about the Disallow lines before the cut",
    nul_sentence = TRUE, severity = "info", directive = "disallow"
  ),
  rule_regular_expression = list(
    codes = "rule_regular_expression",
    cut_safe = "each line is read on its own",
    # No row for a rule a NUL cuts, and the message speaks of every reader.
    nul_sentence = FALSE, severity = "warning"
  ),
  rule_star_led_pattern = list(
    codes = "rule_star_led_pattern",
    cut_safe = "each line is read on its own",
    # Whether it fires never depends on a NUL: a value led by `*` before one
    # is led by `*` on every reading. The value it quotes is Google's, cut at
    # the NUL.
    nul_sentence = FALSE, severity = "info"
  ),
  rule_wildcard_length_split = list(
    codes = "rule_wildcard_length_split",
    cut_skipped = paste("an Allow and a Disallow that readers rank apart by",
                        "how they count `*`"),
    # The message names each reader's answer.
    nul_sentence = FALSE, severity = "warning", directive = "disallow",
    stop = list(intro = rule_length_stop_intro,
                problem = "split the readers that way")
  ),
  rule_slash_pair = list(
    codes = "rule_slash_pair",
    cut_safe = "no later line undoes a pair",
    nul_sentence = TRUE, severity = "info",
    stop = list(intro = slash_pair_stop_intro,
                problem = "be part of such a pair")
  ),
  rule_slash_split = list(
    codes = "rule_slash_split",
    cut_skipped = "a path whose bare and slash forms get different decisions",
    nul_sentence = TRUE,
    stop = list(intro = slash_split_stop_intro,
                problem = "have the same problem")
  ),
  rule_end_anchor_query = list(
    codes = "rule_end_anchor_query",
    cut_skipped = "a `$` rule that the same path with a query added gets past",
    nul_sentence = TRUE, severity = "info",
    stop = list(intro = end_anchor_stop_intro,
                problem = "have the same problem")
  ),
  allow_end_anchor_query = list(
    codes = "allow_end_anchor_query",
    cut_skipped = "an Allow whose `$` shuts out its path with a query added",
    nul_sentence = TRUE, severity = "info",
    stop = list(intro = allow_anchor_stop_intro,
                problem = "have the same problem")
  ),
  allow_index_opens_folder = list(
    codes = "allow_index_opens_folder",
    cut_skipped = paste("an Allow of an index page that opens its folder for",
                        "some readers only"),
    # The message names each reader's answer, and no file with a NUL is asked
    # about.
    nul_sentence = FALSE, directive = "allow",
    stop = list(intro = index_allow_stop_intro,
                problem = "split the readers that way")
  ),
  rule_query_parameter_valueless = list(
    codes = "rule_query_parameter_valueless",
    cut_skipped = paste("a query parameter rule that the parameter without a",
                        "value gets past"),
    nul_sentence = TRUE, severity = "info",
    stop = list(intro = query_valueless_stop_intro,
                problem = "have the same problem")
  ),
  allow_reopens_through_query = list(
    codes = "allow_reopens_through_query",
    cut_skipped = "an Allow that reopens a blocked path through a query",
    nul_sentence = TRUE, severity = "warning",
    stop = list(intro = reopen_stop_intro, problem = "do the same")
  ),
  rule_render_resource_blocked = list(
    codes = "rule_render_resource_blocked",
    cut_skipped =
      "a Disallow that blocks page resources such as scripts or styles",
    nul_sentence = TRUE, severity = "info",
    stop = list(intro = render_resource_stop_intro,
                problem = "have the same problem")
  ),
  rule_prefix_sibling = list(
    codes = "rule_prefix_sibling",
    cut_skipped = "a rule that also matches a longer path listed separately",
    nul_sentence = TRUE, severity = "info",
    stop = list(intro = prefix_sibling_stop_intro,
                problem = "be matched that way")
  )
)

# The order the body_truncated row names the skipped checks in, which is not
# the order they run in.
validation_cut_order <- c(
  "wildcard_inheritance", "user_agent_groups_same_rules",
  "empty_disallow_with_full_block", "search_crawlers_blocked",
  "ai_reader_groups", "ai_answers_blocked_training_open", "query_slash_encoded",
  "allow_for_some_readers", "rule_query_parameter_position",
  "rule_wildcard_length_split", "rule_slash_split", "rule_end_anchor_query",
  "allow_end_anchor_query", "allow_index_opens_folder",
  "rule_query_parameter_valueless",
  "allow_reopens_through_query",
  "rule_render_resource_blocked", "rule_prefix_sibling"
)

# The sentence of the body_truncated row that names the skipped checks. The
# last is no group or rule check: the no_rules row, which a cut body does not
# get either.
cut_skips_sentence <- function() {
  skipped <- unlist(lapply(validation_checks[validation_cut_order], `[[`,
                           "cut_skipped"), use.names = FALSE)
  paste0(
    "Lines past the cut could change what these checks find, so they were ",
    "not run: ",
    paste(c(skipped, "the note that the file has no rules"), collapse = "; "),
    "."
  )
}

# The definition of the check `id`; an error for one that is not defined.
validation_check <- function(id) {
  if (!is.character(id) || length(id) != 1L ||
        !id %in% names(validation_checks)) {
    stop("no validation check is called ", deparse1(id), call. = FALSE)
  }
  validation_checks[[id]]
}

# The rows of check `id`, for a check that returns whole rows
# (ai_training_rows()): the fixed values come from its entry. `severity` and
# `code` are for a check whose rows differ in them.
check_rows <- function(id, line, message, severity = check$severity,
                       code = check$codes) {
  check <- validation_check(id)
  n <- length(line)
  ai_training_rows(line, rep_len(severity, n), rep_len(code, n),
                   rep_len(check$directive, n), message)
}

# Whether the check `id` runs on a body, cut at max_bytes or not. The one
# place that decides it, for the runner and for work done ahead of a check.
check_runs <- function(id, body_truncated) {
  !body_truncated || is.null(validation_check(id)$cut_skipped)
}

# The runner for one document: a function of a check's identifier and its
# result, one of the adapters below around the call of the check. `result` is
# not evaluated for a check that does not run on this body, so what such a
# call reads is not worked out either, and once for one that does.
# `add_rows`: takes the rows, a function of `line`, `severity`, `code`,
# `directive` and `message`. `nul_reading`: nul_reading_sentence().
validation_runner <- function(body_truncated, nul_reading, add_rows) {
  function(id, result) {
    check <- validation_check(id)
    if (check_runs(id, body_truncated)) {
      report_check(check, result, nul_reading, add_rows)
    }
    invisible()
  }
}

# Adds the rows of one check that ran, then, if it stopped at its work budget,
# the one row that says so. The definition gives a field only where the result
# has none.
report_check <- function(check, result, nul_reading, add_rows) {
  rows <- result$rows
  if (length(rows$line) > 0L) {
    fixed <- list(severity = check$severity, directive = check$directive,
                  code = if (length(check$codes) == 1L) check$codes)
    rows <- c(rows, fixed[setdiff(names(fixed), names(rows))])
    add_rows(rows$line, rows$severity, rows$code, rows$directive,
             paste0(rows$message, if (check$nul_sentence) nul_reading))
  }
  stopped <- result$stopped
  if (!is.null(stopped)) {
    problem <- if (is.null(stopped$problem)) check$stop$problem else
      stopped$problem
    add_rows(NA_integer_, "info", "rule_check_stopped", NA_character_,
             paste(check$stop$intro(stopped),
                   slash_stop_counts(stopped, problem)))
  }
}

# The adapters, one per shape a check returns. Each gives report_check() its
# `rows`, the fields the findings hold, and `stopped`, slash_stop()'s counts
# where the check stopped at its budget, which an empty result can carry too.

# Findings as a data frame, one per row; NULL for none. `directive` names the
# column that holds the directive.
check_frame <- function(found, directive = "directive") {
  fields <- c("line", "severity", "code", "message")
  rows <- as.list(found)[intersect(fields, names(found))]
  rows$directive <- found[[directive]]
  list(rows = rows, stopped = attr(found, "stopped"))
}

# Findings as a list of lists, each with the same fields.
check_list <- function(found) {
  fields <- if (length(found) > 0L) {
    intersect(c("line", "severity", "code", "directive", "message"),
              names(found[[1L]]))
  }
  rows <- lapply(stats::setNames(nm = fields), function(field) {
    unlist(lapply(found, `[[`, field))
  })
  list(rows = rows, stopped = attr(found, "stopped"))
}

# Runs every check on one document, in the order of `validation_checks`. The
# result of each stands inside its run_check() call, conditions of its own
# included, so the runner sees every identifier and evaluates nothing for a
# check a cut body skips. The one exception is user_agent_near_miss, found
# first because the check after it leaves its lines out; it runs on a cut body
# too. What only skipped checks read is a promise here, for the same reason.
# - `doc`: the document (validation_document()).
# - `known`: what the directive loop needed first
#   (validation_known_findings()): `hidden`
#   (directive_in_value_rows()), `joined` (joined_user_agent_diagnostics()),
#   `escape_twin` (rule_lowercase_escape_twins()), `prefix_stated` (by line,
#   whether a prefix-key row says what the line does), `tied_canonical` and
#   `tied` (tied_disallow_diagnostics(), by canonical value alone and for the
#   rows), `duplicates` (duplicate_rule_diagnostics()), and `repeat_limit`,
#   what those two left out (repeat_limit()).
# - `fetched`: the body was fetched.
# `add_rows`: as in validation_runner(). `budget`, `extra_crawlers`: as in
# validate_document_bytes().
# Which lines a check leaves to another is decided here and passed on: one
# line, one report. The runner knows nothing of it.
# Of a file longer than Google reads, the checks get the lines it reads, and
# the file_over_size_limit row says so (#134). Only the near-miss rows and
# those on an Allow for some readers see the whole file: they say themselves
# what lies past the window.
run_group_rule_checks <- function(doc, known, add_rows, fetched = FALSE,
                                  budget = NULL, extra_crawlers = NULL) {
  whole <- doc
  whole_stated <- known$prefix_stated
  if (doc$over_window) {
    doc <- validation_document(google_body_window(doc$bytes), doc$stored_bytes,
                               doc$body_truncated, budget)
    known <- validation_known_findings(doc)
  }
  bytes <- doc$bytes
  raw_lines <- doc$raw_lines
  # The size of the file, for the rows that say to add lines to it.
  size <- length(doc$stored_bytes)
  groups <- doc$groups
  views <- doc$views
  has_bom <- doc$has_bom
  body_truncated <- doc$body_truncated
  over_window <- doc$over_window
  agents <- groups$agents
  joined <- known$joined
  nul_lines <- nul_active_lines(raw_lines, doc$nul_counts)
  nul_reading <- nul_reading_sentence(nul_lines)
  run_check <- validation_runner(body_truncated, nul_reading, add_rows)

  # For the rows' sentences on where a crawler no group names goes: whether
  # the file has a `*` group, and one Google reads (ROBO-vcyuktrf).
  has_global_group <- any(whole$groups$groups$global)
  global_read <- any(groups$groups$global)
  # Claude-User reads a body that is not valid UTF-8 otherwise than these
  # checks do, and refuses a long one, so its statements are left out there.
  claude_reads <- claude_reads_bytes(whole$bytes)
  claude_user <- claude_reads && !doc$claude_refuses

  # The text that Cloudflare puts above the site's own (#281). What else the
  # validator would say of how it is written is left out below.
  run_check("cloudflare_managed_text", check_frame(cloudflare_row(doc)))
  folded <- doc$folding$lines
  # Google's matcher reads a User-agent value only up to its first byte
  # outside [A-Za-z_-], so the group names another crawler than written,
  # or none (ROBO-zvhrayhx); the row states the effect and is a warning
  # only when a Google crawler reads the cut (ROBO-txnzyugl). A versioned
  # ClaudeBot value is a warning: ClaudeBot reads the whole value, so the line
  # does not name it (ROBO-frmysrfv).
  run_check("user_agent_cut", check_frame(rbind(
    user_agent_cut_rows(
      agents, has_global_group, groups$groups$group[groups$groups$global],
      over_window, global_read = global_read,
      whole_value = claudebot_versioned_rows(
        whole$groups, truncated = body_truncated,
        read = whole$inside[whole$groups$agents$line]
      ),
      size = if (body_truncated) Inf else size, bare = groups$bing_bare
    ),
    # The other way round: Google's matcher alone reads `* (all robots)` as
    # `*` (#133).
    agent_star_tail_rows(agents)
  )))
  # A value holding a second directive key (ROBO-bkzqgvai): on a User-agent
  # line it takes the user_agent_cut row's place.
  run_check("directive_in_value", check_frame(directive_in_value_findings(
    known$hidden, doc, joined, has_global_group, global_read
  )))
  # A value that looks like a misspelling of a listed crawler
  # (ROBO-zinrdljp), after the rows on its odd characters. The next check
  # leaves its lines out.
  near_miss <- user_agent_near_miss_rows(
    whole$groups, whole$raw_lines, whole$bytes, whole$lines, extra_crawlers,
    truncated = body_truncated, fetched = fetched, claude_user = claude_reads,
    nul_reading = nul_reading, budget = budget
  )
  run_check("user_agent_near_miss", check_frame(near_miss))
  # `Claude`, a product name and not a crawler's (#55).
  run_check("user_agent_product_name", check_frame(
    user_agent_product_name_rows(agents, raw_lines, near_miss$line,
                                 truncated = body_truncated, size = size)
  ))
  # The AI-training policy token (ROBO-kzyfejcv).
  run_check("ai_training", check_frame(ai_training_diagnostics(
    groups, doc$parsed, views, truncated = body_truncated
  )))
  # A User-agent line Google joins to the open group across a directive, or
  # across blank and comment lines only (ROBO-xepnhfgs).
  run_check("user_agent_joined", check_frame(joined))

  # A named group drops the `*` rules for its crawlers (ROBO-gfjotdrr). Its
  # rows come after the empty Disallow beside a full block, but the lines it
  # owns are known here, for the two repeat checks: none on a body it does not
  # run on.
  bing_follows <- bing_crawler_follows(views)
  # Some crawlers have a reader of their own, which may not give them the
  # groups that name them, or not alone, or may match a path otherwise. The
  # rows below are asked of it (R/validate-own-readers.R).
  own <- doc$own
  inheritance <- if (check_runs("wildcard_inheritance", body_truncated)) {
    wildcard_inheritance_diagnostics(
      groups, claude_user = claude_user,
      obeyed = own_bing_lines(doc, own), who = own$named$who,
      reopens = function(...) reader_reopens(doc, own, ...),
      as_google = length(nul_lines) > 0L, most = max(budget, 6e7),
      views = views, size = size, line_bytes = lengths(raw_lines)
    )
  }
  # A line a join, cut, hidden-directive or inheritance report owns is
  # skipped. A cut line that Google drops at its window is skipped too,
  # though it has no report: these rows say what Google reads.
  told_lines <- c(joined$line, agents$line[agents$cut | agents$hidden])
  inheritance_lines <- wildcard_inheritance_owned(inheritance)
  owned_lines <- c(told_lines, inheritance_lines)
  # A crawler named again in a later group (ROBO-vnhirero).
  run_check("user_agent_repeated_group", check_frame(
    repeated_group_diagnostics(groups, skip = told_lines,
                               owned = inheritance_lines,
                               claude_user = claude_user, has_bom = has_bom,
                               bing_follows = bing_follows, views = views,
                               own = own, ties = function(...) {
                                 repeated_tie_sentences(
                                   ..., groups = groups, own = own,
                                   views = views,
                                   unread = known$repeat_limit$lines,
                                   readings = function() {
                                     rule_readings(bytes, groups, views)
                                   }, truncated = body_truncated || over_window
                                 )
                               }, marked = doc$marked,
                               effect = cloudflare_effect(doc))
  ))
  # A name repeated within one group (ROBO-wnuttuit).
  run_check("user_agent_duplicate_in_group", check_frame(
    user_agent_duplicate_in_group_diagnostics(groups, skip = owned_lines,
                                              claude_user = claude_user,
                                              has_bom = has_bom, views = views)
  ))
  # The rules as written, for the check below and the trailing-slash ones.
  delayedAssign("written", slash_written_rules(
    raw_lines[groups$rules$line], groups$rules$line,
    doc$parsed$missing_colon[match(groups$rules$line, doc$parsed$line)],
    groups$rules$empty
  ))
  # Separate groups with the same rules as written, which could share one
  # group (ROBO-rdxgnqhw). A joined or cut User-agent line, and a line a NUL
  # cuts on Google's reading only, keep their group out.
  # These lines are Google's, and Google and the package's Bing and Yandex
  # backends all end a line at a lone CR too (robotstxtbing 0.2.0,
  # robotstxtyandex 0.3.0; ROBO-gwmdrbrv), so a body with CR line ends
  # runs. A body over 512,000 bytes, the engine window, gets no row: the
  # package's `yandex` ruleset reads a fetched file over 512,000 bytes as
  # allow-all (ROBO-wjgpdpcv; Yandex documents 500 KB,
  # design/engine-profiles.md section 7, [documented]), and Google reads only
  # the first 512,000 bytes, so a group moved across that limit changes its
  # rules.
  # A User-agent line whose value holds a second directive key is cut, or
  # makes its group a `*` group, so its group is out already (ROBO-bkzqgvai).
  run_check("user_agent_groups_same_rules", check_frame(if (!over_window) {
    same_rules_group_diagnostics(
      groups, doc$parsed, written, raw_lines,
      skip = c(joined$line, agents$line[agents$cut], nul_lines,
               agents$line[cloudflare_holds(folded, agents$line)])
    )
  }))
  # An empty Disallow and a full block one crawler follows: Google and Bing
  # block, Yandex allows (ROBO-vnhirero).
  run_check("empty_disallow_with_full_block", check_frame(
    empty_disallow_full_block_diagnostics(groups, bing_follows = bing_follows,
                                          views = views)
  ))
  run_check("wildcard_inheritance", check_list(inheritance))
  # A search crawler that may crawl no page (#278), before the row on whom a `*`
  # block does not stop, which is hard to follow without it. This one and the
  # one on AI companies below say nothing of a file that readers end or refuse
  # apart.
  judged <- length(nul_lines) == 0L && !doc$claude_refuses
  run_check("search_crawlers_blocked", check_frame(if (judged) {
    search_blocked_diagnostics(doc)
  }))
  # Groups an AI reader does not obey, and a vendor's tokens named in part
  # (ROBO-frmysrfv). Yandex's matcher can read a group past Google's window.
  run_check("ai_reader_groups", check_frame(
    ai_reader_group_diagnostics(groups, whole$views, function(tokens) {
      google_agent_literal(raw_lines[agents$line], agents, doc$parsed, tokens)
    }, size = size, line_bytes = lengths(raw_lines), folded = folded)
  ))
  # An AI company that may train on the site and not open it for its users'
  # questions (#280).
  run_check("ai_answers_blocked_training_open", check_frame(if (judged) {
    ai_answers_blocked_diagnostics(doc, claude_user = claude_user)
  }))
  # The rules a NUL cuts. Google's reading only: the package's Bing and
  # Yandex matchers read another rule there.
  delayedAssign("nul_cut", nul_cut_rule_lines(groups$rules, raw_lines,
                                              doc$nul_counts))
  # The rules that read like a regular expression (#282). The checks that say
  # how to write a rule, or what it misses, leave their lines out, as they take
  # each for the plain pattern that the writer meant to be something else.
  delayedAssign("regular", regex_rule_diagnostics(groups, nul_cut))
  delayedAssign("regular_lines", attr(regular, "lines"))
  # A Disallow query holding `/`, which Claude-User reads as `%2F`
  # (ROBO-zhoqyxnx). A Disallow an identical Allow ties does not count. The
  # row is Claude-User's alone, so a body Claude-User reads decoded, or
  # refuses, draws none.
  run_check("query_slash_encoded", check_frame(if (claude_user) {
    query_slash_diagnostics(
      groups, skip = c(vapply(known$tied_canonical, `[[`, integer(1L), "line"),
                       known$repeat_limit$lines,
                       regular_lines)
    )
  }))
  # A Disallow an identical Allow ties never applies (ROBO-fdhmlvwm). A
  # prefix-key line's own row says so.
  tied_lines <- vapply(known$tied, `[[`, integer(1L), "line")
  run_check("disallow_tied_by_allow",
            check_list(cloudflare_tied(
              known$tied[!known$prefix_stated[tied_lines]], doc
            )))
  # An Allow only some readers apply, so that they allow what a Disallow
  # blocks for others: one with its pattern (#70), or another (#60). A
  # prefix-key Disallow's own row speaks for a tie.
  run_check("allow_for_some_readers", check_frame(partial_allow_diagnostics(
    whole, function() rule_readings(whole$bytes, whole$groups, whole$views),
    skip = which(whole_stated), regular = regular_lines, budget = budget
  )))
  # A rule an earlier identical rule already gives the same crawlers has
  # no effect (ROBO-xexjgecr). Where the work limit left out patterns, one row
  # says so for this check and disallow_tied_by_allow, which share it (#164).
  duplicates <- known$duplicates
  attr(duplicates, "stopped") <- known$repeat_limit$stopped
  run_check("duplicate_rule", check_frame(duplicates, directive = "type"))
  # A lower-case-escape twin's own row reports it (ROBO-nvzzjubl), so the
  # checks of query rules leave it out.
  twins <- which(!is.na(known$escape_twin))
  # A query-parameter rule that misses the parameter in a later position
  # (ROBO-fuhcwaom). An `&` twin silences it, but not one a NUL cuts, which
  # still misses the URL on Bing and Yandex.
  run_check("rule_query_parameter_position", check_frame(
    query_parameter_position_diagnostics(
      groups, skip = c(twins, regular_lines), nul_cut = nul_cut
    ),
    directive = "type"
  ))
  # Disallows whose pattern holds a query delimiter: robots.txt controls
  # crawling, not indexing (ROBO-jnnnkyat). One note for the file. A Disallow
  # not read for a tie (repeat_limit()) may have one, so it does not count.
  run_check("rule_query_crawl_not_index", check_frame(
    query_index_note_diagnostics(groups, skip = c(twins, tied_lines,
                                                  known$repeat_limit$lines))
  ))
  # A rule that reads like a regular expression (#282).
  run_check("rule_regular_expression", check_frame(regular))
  # Allow and Disallow patterns led by `*`, outside RFC 9309's path-pattern
  # grammar (ROBO-ktmnbirm). One note for the file.
  run_check("rule_star_led_pattern",
            check_frame(star_led_pattern_diagnostics(groups)))
  # An Allow and a Disallow that Google and Bing rank one way and Yandex the
  # other, by how they count `*` and a final `$` (ROBO-uhmkmzfw).
  run_check("rule_wildcard_length_split", check_frame(
    rule_length_split_diagnostics(
      bytes, groups, function() rule_readings(bytes, groups, views),
      budget = budget
    )
  ))
  # A literal `P` and `P/` of one type for the same crawlers (ROBO-roypaoox).
  run_check("rule_slash_pair",
            check_frame(slash_pair_diagnostics(groups, budget = budget,
                                               own = own)))
  # A crawler decides the bare URL `P` and the slash URL `P/` of a literal
  # rule differently (ROBO-roypaoox). A warning where a group naming
  # Claude-User drops a Disallow for it (ROBO-frmysrfv, slash_claude_user());
  # not on a body Claude-User reads decoded.
  run_check("rule_slash_split", check_frame(slash_split_diagnostics(
    groups, written = written, budget = budget, claude_user = claude_user,
    own = own, skip = regular_lines
  )))
  # A `$`-anchored Disallow that the same path with a query added escapes
  # (ROBO-nzcvlsvk). A rule a NUL cuts is read as Google cuts it, and its
  # row names no line to add (ROBO-yhkaugan).
  run_check("rule_end_anchor_query", check_frame(end_anchor_diagnostics(
    groups, written = written, budget = budget, nul_cut = nul_cut,
    own = own, size = size, skip = regular_lines, views = views
  )))
  # An Allow that ends in `$` under a full block, which opens its path without a
  # query only (#41).
  run_check("allow_end_anchor_query", check_frame(allow_anchor_diagnostics(
    groups, written = written, budget = budget, own = own,
    skip = regular_lines
  )))
  # An Allow of an index page, which opens its folder on Google's matcher and
  # not on others (#207). Past Google's window and at a NUL the readers read
  # other files.
  run_check("allow_index_opens_folder", check_frame(
    if (!over_window && length(nul_lines) == 0L) {
      index_allow_diagnostics(doc, claude = claude_user, budget = budget)
    }
  ))
  # A `?name=` Disallow that the same parameter written without a value
  # escapes (ROBO-aswiwvuu). A rule a NUL cuts is read as Google cuts it,
  # from the groups; `written` is passed for parity with
  # end_anchor_diagnostics().
  run_check("rule_query_parameter_valueless", check_frame(
    query_valueless_diagnostics(groups, written = written,
                                skip = c(twins, regular_lines),
                                budget = budget, own = own)
  ))
  # An Allow led by `*` or `/*` that names a path and so also matches
  # inside a query, reopening a URL a Disallow blocks (ROBO-micbpqbc).
  run_check("allow_reopens_through_query", check_frame(
    allow_reopens_diagnostics(groups, written = written, budget = budget,
                              own = own)
  ))
  # A Disallow that blocks a file type a page may load to show its
  # content (ROBO-dwywkpes).
  run_check("rule_render_resource_blocked", check_frame(
    render_resource_diagnostics(groups, written = written, budget = budget,
                                own = own)
  ))
  # A literal rule whose path the same crawlers' rules also list as a
  # sibling it matches, with the same type (ROBO-otomgbge).
  run_check("rule_prefix_sibling", check_frame(
    prefix_sibling_diagnostics(groups, written = written, budget = budget,
                               own = own)
  ))
}

# The lines holding a NUL before any `#`. One after it sits in a comment every
# engine ignores, so it changes no group.
nul_active_lines <- function(raw_lines, nul_counts) {
  lines <- which(nul_counts > 0L)
  lines[vapply(raw_lines[lines], function(line_bytes) {
    hash <- match(as.raw(0x23), line_bytes)
    is.na(hash) || match(as.raw(0x00), line_bytes) < hash
  }, logical(1L))]
}

# The sentence of a check that reads the parser's groups, in a file with such
# lines, `nul_lines` (already a `nul_byte` error); else "". The groups are
# Google's only: the parser and Google's matcher end a line at its first NUL
# (ROBO-pvqrfvol, after Google's robots.cc). So each such finding names
# Google's reading (ROBO-xuusttbp), and only that: no source says how Bing or
# Yandex read a NUL. The package's Bing backend keeps it as payload, but
# design/robotstxtbing-v2-spec.md section 9.1 calls that project
# behavior, and inst/yandex-corpus has no NUL case (ROBO-xvbrlqln).
nul_reading_sentence <- function(nul_lines) {
  if (length(nul_lines) > 0L) {
    " This is Google's reading, which ends each line at its first NUL."
  } else {
    ""
  }
}

# The lines of the non-empty `rules` whose value a NUL cuts.
nul_cut_rule_lines <- function(rules, raw_lines, nul_counts) {
  lines <- rules$line[nul_counts[rules$line] > 0L & !rules$empty]
  lines[vapply(raw_lines[lines], rule_cut_by_nul, logical(1L))]
}

# The lines `inheritance` (wildcard_inheritance_diagnostics(), or NULL) owns,
# those of a row it left out among them (its "owned" attribute).
wildcard_inheritance_owned <- function(inheritance) {
  owned <- attr(inheritance, "owned")
  if (is.null(owned)) unlist(lapply(inheritance, `[[`, "owned")) else owned
}

# The directive_in_value rows of `hidden` (directive_in_value_rows()). They
# state what Google reads, so a line it drops at the end of its window gets
# none. The other arguments are as in run_group_rule_checks().
directive_in_value_findings <- function(hidden, doc, joined, has_global_group,
                                        global_read) {
  if (nrow(hidden) == 0L) {
    return(NULL)
  }
  data.frame(
    line = hidden$line, directive = hidden$directive,
    message = directive_in_value_messages(
      hidden, doc$groups, has_global_group,
      joined$line[joined$code == "user_agent_joined_across_directive"],
      doc$body_truncated, doc$over_window, global_read = global_read
    ),
    stringsAsFactors = FALSE
  )
}
