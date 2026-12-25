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
#' `"user-triggered"` role below. Every decision is
#' [robots_evaluate_text_v1()]'s, by Google's way of reading a robots.txt.
#' Other companies may read the same file differently.
#'
#' @param robots_txt The robots.txt file: one string, or a raw vector of its
#'   bytes. Not a URL: see [robots_fetch()] and [robots_body()] to fetch one.
#' @param paths Character vector of paths on the site to try, each starting
#'   with `/`, with its query string if it has one: `"/news/story.html?id=1"`.
#'   The home page, `/`, is always tried first.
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
#'   * `vendor`, `token`: the company, and the name it documents.
#'   * `role`: what the company says the name is for. `"training"`: collects
#'     content for training AI models. `"search"`: finds or indexes pages for
#'     search results or answers. `"user-triggered"`: opens a page because a
#'     user asked. `"control"`: a name that only governs how content is used;
#'     no crawler visits under it. Several are separated by `|`.
#'   * `status`: `"current"`, or `"retired"` when the company says, with a
#'     date, that the name is no longer used. It changes nothing in the
#'     decisions.
#'   * `note`: what else to know about the name, `""` for none.
#'
#' What the file says to it, the same for every path:
#'   * `named`: whether a `User-agent` line holds exactly this name, in upper
#'     or lower case. `ClaudeBot/1.0` does not name `ClaudeBot`, though its
#'     rules can still apply; `rules_from` shows that.
#'   * `named_lines`, `named_as`: the lines that name it, and the name as each
#'     spells it, separated by `"; "`; `NA` when none does.
#'   * `rules_from`: which rules apply. `"specific"`: those of a group for
#'     this crawler. `"wildcard"`: those of the `User-agent: *` groups, as no
#'     group is for this crawler. `"none"`: the file has neither, so nothing
#'     restricts it. A specific group replaces the `*` rules completely, also
#'     for a path that none of its own rules mentions.
#'   * `group_lines`: the first and last line of each group that applies,
#'     such as `"12-15; 40-41"`; `NA` when `rules_from` is `"none"`.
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
#'     group for this name, as [robots_evaluate_text_v1()] reports it.
#'
#' @section The list of names:
#' It covers the main names that OpenAI, Anthropic, Google, Perplexity, Meta
#' and Common Crawl document for AI training, search and user requests, with
#' Googlebot. It is not every AI crawler, nor every crawler of these
#' companies: names for ads, link previews or images are left out. So are
#' names a company no longer mentions but never said it retired, such as
#' `anthropic-ai`. Use [robots_inspect_user_agents()] to see every name a file
#' holds.
#'
#' Each row of `registry` gives, for the name itself (`identity_`), its `role_`
#' and its `status_`, the company's page (`source_url`), that page's date
#' (`source_date`) and the day it was read (`retrieved_date`). `date_basis` is
#' `"stated"` when the page shows its date, and `"saved"` when it shows none
#' and the date is the day it was read.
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
#' # Which current names does the file not mention?
#' home$token[!home$named & home$status == "current"]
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
  token <- rep(registry$token, each = length(paths))
  # The host is a placeholder: robots.txt rules see only the path and query.
  evaluated <- robots_evaluate_text_v1(
    body, rep(paste0("https://example.com", paths), nrow(registry)), token,
    robots_policy_ruleset = "google", matcher_backend = "google"
  )
  results <- evaluated$results
  who <- registry[c("vendor", "token", "role", "status", "note")]
  what <- vendor_coverage_groups(body, registry$token)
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
  if (!is.character(paths) || !all(startsWith(paths, "/") %in% TRUE)) {
    robots_abort(
      paste("`paths` must be a character vector of paths that start with `/`,",
            "such as \"/news/\"."),
      "robotstxtr_invalid_paths"
    )
  }
  unique(c("/", paths))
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
  members <- rbind(agents[c("group", "line")],
                   reading$groups$rules[c("group", "line")])
  last <- tapply(members$line, members$group, max)
  first <- reading$groups$groups$first_line
  span <- ifelse(first == last, first, paste0(first, "-", last))
  written <- vendor_coverage_names(reading)
  global <- unique(agents$group[agents$global])
  rows <- lapply(ascii_lower(tokens), function(key) {
    # No agent line of a cut or unreadable value is a mention: its text is NA
    # or longer than the token.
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

# The whole value of each User-agent line Google reads, as written: without
# the blanks around it and the comment, but not cut at a NUL (NA instead) or
# at the parser's line buffer, as the parser's own value would be.
vendor_coverage_names <- function(reading) {
  line <- reading$groups$agents$line
  bytes <- google_body_split(reading$bytes, reading$lines[line, ])
  missing_colon <- reading$parsed$missing_colon[
    match(line, reading$parsed$line)
  ]
  vapply(seq_along(line), function(k) {
    inspect_agent_text(inspect_agent_field(
      bytes[[k]], line[[k]] == 1L, isTRUE(missing_colon[[k]])
    )$value)
  }, character(1L))
}

vendor_coverage_join <- function(x) {
  if (length(x) == 0L) NA_character_ else paste(x, collapse = "; ")
}
