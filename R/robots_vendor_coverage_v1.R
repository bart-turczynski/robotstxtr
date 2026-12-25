#' Report what a robots.txt says to each documented AI crawler
#'
#' Experimental. Takes one robots.txt file and answers, for every name on a
#' small, sourced list of AI crawler names and for each path you give: does
#' the file name this crawler, which of its rules apply to it, and may it
#' fetch the path? It makes no network request.
#'
#' The report says what the file expresses, not what a company does. An
#' `"allow"` is not proof that a crawler visits, and a `"disallow"` is not
#' proof that it stays away. OpenAI, Google, Perplexity and Meta write that
#' robots.txt may not apply to pages fetched because a user asked, the
#' `"user-triggered"` role below; `note` says so for each such name. Every
#' decision is [robots_evaluate_text_v1()]'s, by Google's way of reading a
#' robots.txt. Other companies may read the same file differently.
#'
#' @param robots_txt The contents of the robots.txt file, not its path or URL:
#'   one string, or a raw vector of its bytes. To read a file:
#'   `readBin(file, "raw", file.size(file))`. To fetch one, use
#'   [robots_fetch()]: where `robots$fetch_outcome` of its result is
#'   `"fetched"`, `robots$body[[1]]` holds the bytes. Text without any
#'   `User-agent` line gives a warning of class
#'   `robotstxtr_no_user_agent_line`, unless it is empty: no rule in it applies
#'   to anyone, which is also what a file name or a web page looks like.
#' @param paths Character vector of paths on the site to try, each starting
#'   with `/`, with its query string if it has one: `"/news/story.html?id=1"`.
#'   Letters outside ASCII must be percent-encoded, in upper case, as crawlers
#'   request them: `"/caf%C3%A9/"`. The home page, `/`, is always tried first,
#'   and a repeated path is tried once.
#'
#' @return A list:
#'   * `coverage`: a data frame with one row per crawler name and path, in the
#'     list's order (`vendor`, `token`), then in the order of the paths.
#'   * `registry`: the list of names the report covers, one row per `token`,
#'     with the source of each statement about it.
#'   * `registry_revision`: the revision of that list.
#'   * `contract_id`, `contract_schema_revision`: the version of the evaluator
#'     behind the decisions, as in [robots_engine_contract_v1()].
#'   * `body_truncated`: `TRUE` when the file is longer than the 512,000 bytes
#'     Google reads. The report then covers only the lines inside them.
#'   * `schema_version`: `"1"`, the version of this layout.
#'
#' @section Columns of `coverage`:
#' Who the crawler is, from the list:
#'   * `vendor`, `token`: the company, and the name it documents. For some
#'     names it documents no use in robots.txt, so a rule for them may do
#'     nothing: see `note`.
#'   * `role`: what the company says the name is for. `"training"`: collects
#'     content for training AI models. `"search"`: finds or indexes pages for
#'     search results or answers. `"user-triggered"`: opens a page because a
#'     user asked. `"control"`: a name that only governs how content is used;
#'     no crawler visits under it. The one here is `Google-Extended`, for AI
#'     training among other uses, so count it when you ask about training.
#'     Several roles would be separated by `|`.
#'   * `status`: `"current"`, or `"retired"` when the company says, with a
#'     date, that the name is no longer used. It changes nothing in the
#'     decisions.
#'   * `note`: what else the company's page says that matters here, such as
#'     that robots.txt may not apply; `""` for none.
#'
#' What the file says to it, the same for every path:
#'   * `named`: whether a `User-agent` line Google reads holds exactly this
#'     name, in upper or lower case. `ClaudeBot/1.0` does not name `ClaudeBot`,
#'     though its rules can still apply; `rules_from` shows that. So `FALSE`
#'     does not mean that the file has no rules for the crawler.
#'   * `named_lines`, `named_as`: the lines that name it, and the name as each
#'     spells it, separated by `"; "`; `NA` when none does.
#'   * `rules_from`: which rules apply. `"specific"`: those of a group for
#'     this crawler. `"wildcard"`: those of the `User-agent: *` groups, as no
#'     group is for this crawler. `"none"`: the file has neither, so nothing
#'     restricts it. A specific group replaces the `*` rules completely, also
#'     for a path that none of its own rules mentions.
#'   * `group_lines`: each group that applies, from its first `User-agent` line
#'     to its last `User-agent`, `Allow` or `Disallow` line, such as
#'     `"12-15; 40-41"`; `NA` when `rules_from` is `"none"`.
#'
#' What follows for the path:
#'   * `path`: the path tried.
#'   * `url_decision`: `"allow"` or `"disallow"`; `NA` when the path could not
#'     be evaluated, which is not an allow. A decision holds for its own path
#'     only: with `Disallow: /` and `Allow: /ads/`, `/` is disallowed and
#'     `/ads/` is not.
#'   * `reason`: `"rule_allow"` or `"rule_disallow"` when a rule decided,
#'     `"default_allow"` when no rule matches the path, otherwise why there is
#'     no decision.
#'   * `matched_line`, `matched_rule_type`, `matched_rule_value`: the rule
#'     that decided: its line, `"allow"` or `"disallow"`, and its path.
#'     `NA`, `"none"` and `NA` when no rule did.
#'   * `matcher_status`, `error_message`: `"evaluated"` and `NA`, or what went
#'     wrong.
#'   * `group_selection`, `group_selection_provenance`,
#'     `group_selection_source`, `group_note`: how the evaluator chooses a
#'     group for this name, as [robots_evaluate_text_v1()] reports it. They
#'     describe Google's matcher, not the company in `vendor`.
#'
#' @section The list of names:
#' It covers the main names that OpenAI, Anthropic, Google, Perplexity, Meta
#' and Common Crawl document for AI training, search and user requests, with
#' Googlebot. It is not every AI crawler: those of Apple, Amazon, ByteDance,
#' Microsoft and others are not covered. Nor is it every crawler of these six:
#' names for ads, link previews or images are left out, and so are names a
#' company no longer mentions but never said it retired, such as
#' `anthropic-ai`. Use [robots_inspect_user_agents()] to see every name a file
#' holds. The report reads `User-agent` groups only, not a general "no AI
#' training" signal, which Anthropic writes it will follow where a file does
#' not name ClaudeBot.
#'
#' `registry` has three sourced statements in each row: that the name is the
#' company's (columns `identity_source_url`, `identity_source_date`,
#' `identity_date_basis`, `identity_retrieved_date`), its role
#' (`role_source_url` and so on) and its status (`status_source_url` and so on).
#' They give the company's page, that page's date, and the day it was read. The
#' date basis is `"stated"` when the page shows its date, and `"saved"` when it
#' shows none and the date is the day it was read.
#'
#' @seealso [robots_inspect_user_agents()] for the names a file holds,
#'   [robots_validate_text()] for its mistakes, and
#'   [robots_evaluate_text_v1()] for any other crawler name.
#' @examples
#' text <- paste(
#'   "User-agent: *",
#'   "Disallow: /search",
#'   "",
#'   "User-agent: GPTBot",
#'   "User-agent: ClaudeBot",
#'   "Disallow: /",
#'   "Allow: /advertising/",
#'   sep = "\n"
#' )
#' report <- robots_vendor_coverage_v1(text, c("/news/", "/advertising/"))
#' coverage <- report$coverage
#'
#' # Who may fetch the home page, and by which rules?
#' home <- coverage[coverage$path == "/", ]
#' home[c("vendor", "token", "role", "named", "rules_from", "url_decision")]
#'
#' # Which current names have no rules of their own? Read their notes before
#' # adding any: robots.txt may not be the way to reach them.
#' home[home$rules_from != "specific" & home$status == "current",
#'      c("vendor", "token", "role", "note")]
#'
#' # The rule behind each decision for one crawler:
#' coverage[coverage$token == "GPTBot",
#'          c("path", "url_decision", "matched_line", "matched_rule_value")]
#'
#' # Where the list's statements come from:
#' report$registry[c("token", "status", "status_source_url",
#'                   "status_source_date")]
#' @export
robots_vendor_coverage_v1 <- function(robots_txt, paths = "/") {
  paths <- vendor_coverage_paths(paths)
  body <- text_body_bytes_v1(validate_robots_txt(robots_txt))
  registry <- ai_vendor_tokens()
  what <- vendor_coverage_groups(body, registry$token)
  token <- rep(registry$token, each = length(paths))
  # The host is a placeholder: robots.txt rules see only the path and query.
  evaluated <- robots_evaluate_text_v1(
    body, rep(paste0("https://example.com", paths), nrow(registry)), token,
    robots_policy_ruleset = "google", matcher_backend = "google"
  )
  results <- evaluated$results
  who <- registry[c("vendor", "token", "role", "status", "note")]
  row <- match(token, registry$token)
  coverage <- data.frame(
    who[row, ], what[row, ], path = rep(paths, nrow(registry)),
    results[c("url_decision", "reason", "matched_line", "matched_rule_type",
              "matched_rule_value", "matcher_status", "error_message",
              "group_selection", "group_selection_provenance",
              "group_selection_source", "group_note")],
    row.names = NULL, stringsAsFactors = FALSE
  )
  list(
    schema_version = "1",
    registry_revision = registry$revision[[1L]],
    contract_id = attr(evaluated, "contract_id"),
    contract_schema_revision = attr(evaluated, "schema_revision"),
    body_truncated = length(body) > google_body_limit(),
    coverage = coverage,
    registry = registry[names(registry) != "revision"]
  )
}

# `/` first, then the caller's paths, each once.
vendor_coverage_paths <- function(paths) {
  if (!is.character(paths) || !all(grepl("^/", paths, useBytes = TRUE))) {
    robots_abort(
      paste("`paths` must be a character vector of paths that start with `/`,",
            "such as \"/news/\"."),
      "robotstxtr_invalid_paths"
    )
  }
  coded <- vapply(paths, function(path) {
    all(charToRaw(path) < as.raw(0x80))
  }, logical(1L), USE.NAMES = FALSE)
  # The matcher encodes a rule's letters but takes the URL as given, so `/é`
  # would pass a rule that blocks it.
  if (!all(coded)) {
    robots_abort(
      paste("`paths` must be percent-encoded, as crawlers request them:",
            "\"/caf%C3%A9/\" for a path with an accented e."),
      "robotstxtr_invalid_paths"
    )
  }
  unique(c("/", unname(paths)))
}

# What the file says to each of `tokens`, one row each: the User-agent lines
# that name it and the groups whose rules Google's matcher applies to it. Both
# come from Google's own parse of the lines inside its window, never from the
# evaluator's `group_token`, which is "*" also in a file with no `*` group. A
# token selects its own groups, else the `*` groups, as the matcher does for
# every token without a row in google_crawler_tokens_v1(); a test keeps those
# off the registry.
vendor_coverage_groups <- function(body, tokens) {
  reading <- google_body_reading(body)
  agents <- reading$groups$agents
  if (nrow(agents) == 0L && length(body) > 0L) vendor_coverage_warn_none()
  members <- rbind(agents[c("group", "line")],
                   reading$groups$rules[c("group", "line")])
  last <- tapply(members$line, members$group, max)
  first <- reading$groups$groups$first_line
  span <- ifelse(first == last, first, paste0(first, "-", last))
  written <- google_agent_literal(
    google_body_split(reading$bytes, reading$lines[agents$line, ]),
    agents, reading$parsed, tokens
  )
  global <- unique(agents$group[agents$global])
  rows <- lapply(ascii_lower(tokens), function(key) {
    at <- which(ascii_lower(written) == key)
    own <- unique(agents$group[!agents$global & agents$key == key])
    groups <- if (length(own) > 0L) own else global
    data.frame(
      named = length(at) > 0L,
      named_lines = vendor_coverage_join(agents$line[at]),
      named_as = vendor_coverage_join(written[at]),
      rules_from = if (length(own) > 0L) {
        "specific"
      } else if (length(global) > 0L) {
        "wildcard"
      } else {
        "none"
      },
      group_lines = vendor_coverage_join(span[groups]),
      stringsAsFactors = FALSE
    )
  })
  do.call(rbind, rows)
}

# Which of the `tokens` each User-agent line names literally: the name as the
# line spells it, else NA. A line names a token when Google's matcher reads
# that token from it and its whole value, without the blanks around it and the
# comment, is the token in any ASCII case. So a value that goes on after the
# token, one holding a NUL and one the parser's line buffer cuts name none.
# `agents` are the lines (google_body_groups()), `bytes` their bytes and
# `parsed` Google's parse. The one naming rule of robots_vendor_coverage_v1()
# and of agent_family_partial.
google_agent_literal <- function(bytes, agents, parsed, tokens) {
  missing_colon <- parsed$missing_colon[match(agents$line, parsed$line)]
  literal <- rep(NA_character_, nrow(agents))
  for (k in which(agents$key %in% ascii_lower(tokens))) {
    value <- inspect_agent_text(inspect_agent_field(
      bytes[[k]], agents$line[[k]] == 1L, isTRUE(missing_colon[[k]])
    )$value)
    if (ascii_lower(value) %in% agents$key[[k]]) literal[[k]] <- value
  }
  literal
}

vendor_coverage_warn_none <- function() {
  warning(structure(
    class = c("robotstxtr_no_user_agent_line", "warning", "condition"),
    list(
      message = paste(
        "`robots_txt` has no User-agent line, so no rule applies to any",
        "crawler. It must be the contents of the file, not its path or URL."
      ),
      call = NULL
    )
  ))
}

vendor_coverage_join <- function(x) {
  if (length(x) == 0L) NA_character_ else paste(x, collapse = "; ")
}
