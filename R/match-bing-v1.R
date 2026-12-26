# Engine-aware Bing matcher adapter (ROBO-qetsyvwv, BI5).
#
# `match_bing_v1()` maps the native robotstxtbing batch binding (BI4,
# R/bing-native.R) onto the host per-row result shape, applying the normative
# SS10/SS11 status/reason/error and exact-byte raw-value mappings of
# design/robotstxtbing-integration-v2-spec.md. It is the callable the atomic v2
# activation registers for the `bing` backend.
#
# BATCH SHAPE (parse-once per distinct body, BI-V2-DISPATCH).
# `evaluate_rows_v1()` gathers every `bing` row and invokes this adapter ONCE in
# batch form, through the one batch interface every matcher adapter has
# (ROBO-bukqpjli). The one exception is the disagreement flag (ADR 0002,
# ROBO-bnvdmdjr): a second batch call reads the other URL form of the rows
# whose two forms differ, so only their bodies are parsed again.
# `bing_evaluate_batch()` parses each DISTINCT body exactly once and evaluates
# every row selecting it in a single native call. The batching (recycling,
# target bytes, distinct-body grouping, frame assembly) is the shared module in
# R/matcher-batch-v1.R (ROBO-iwmtdutk), which the Yandex adapter uses too.
#
# ENGINE-PURE. This adapter shares no parser, group selector, access matcher, or
# URL normalizer with Google or Yandex (spec SS4): what it shares is only that
# package-owned batching and result transport. The status mapping below is
# Bing's own; its request-target extractor and native call live in
# R/bing-native.R.

# An NA product token crosses the cpp11 boundary as the string "NA", which is
# in RFC 9309's identifier grammar, so EvaluateToken would decide it. Send the
# empty string instead, which is outside the grammar: the core returns its
# not-evaluated status (bing `unsupported_profile`, yandex
# `unsupported_crawler`). Shared by match_bing_v1() and match_yandex_v1().
matcher_token_na_as_refused_v1 <- function(product_tokens) {
  product_tokens <- as.character(product_tokens)
  product_tokens[is.na(product_tokens)] <- ""
  product_tokens
}

# Map the native Bing columns onto SS10 matcher_status, reason and the error
# columns.
bing_map_native_v1 <- function(native, url_decision) {
  n <- length(url_decision)
  parse_status <- native$native_parse_status
  eval_status <- native$native_evaluation_status

  # A parse ceiling yields no Policy: native_evaluation_status is NA and the
  # parse limit lives in native_parse_status. Otherwise the row carries an exact
  # EvaluationStatus.
  parse_failed <- is.na(eval_status)
  evaluated <- !parse_failed & eval_status == "evaluated"
  unsupported <- !parse_failed & eval_status == "unsupported_profile"
  invalid_target <- !parse_failed & eval_status == "invalid_request_target"
  target_limit <-
    !parse_failed & eval_status == "request_target_limit_exceeded"
  work_limit <- !parse_failed & eval_status == "work_limit_exceeded"

  # SS10.2 folding: the four parse limits + request-target-limit collapse into
  # matcher_input_limit_exceeded (distinguished by `reason`); work_limit is its
  # own status; unsupported_profile and invalid_request_target stand alone.
  matcher_status <- rep(NA_character_, n)
  matcher_status[evaluated] <- "evaluated"
  matcher_status[parse_failed | target_limit] <- "matcher_input_limit_exceeded"
  matcher_status[unsupported] <- "unsupported_profile"
  matcher_status[invalid_target] <- "invalid_request_target"
  matcher_status[work_limit] <- "matcher_work_limit_exceeded"

  # SS10.1 reasons are DERIVED from the native decision source, rule type, and
  # access. The shipped Bing profile never emits the effective-empty native
  # shape (an empty Disallow is inert -> default_allow), but the branch is kept
  # for faithfulness: source rule + access allow + type disallow.
  src <- native$decision_source
  rule_type <- native$matched_rule_type
  reason <- rep(NA_character_, n)
  reason[evaluated & src == "default_allow"] <- "default_allow"
  reason[evaluated & src == "rule" & rule_type == "allow"] <- "rule_allow"
  reason[evaluated & src == "rule" & rule_type == "disallow" &
           url_decision == "disallow"] <- "rule_disallow"
  reason[evaluated & src == "rule" & rule_type == "disallow" &
           url_decision == "allow"] <- "effective_empty_disallow"
  # Non-evaluated reasons: the four parse limits pass their exact native name
  # through; the EvaluationStatus outcomes carry their own stable reason.
  reason[parse_failed] <- parse_status[parse_failed]
  reason[unsupported] <- "unsupported_profile"
  reason[invalid_target] <- "invalid_request_target"
  reason[target_limit] <- "request_target_limit_exceeded"
  reason[work_limit] <- "work_limit_exceeded"

  # SS10.2 errors: every non-evaluated outcome is an `input`-stage schema error
  # with a stable class; the message is human-readable and non-normative.
  input_limit <- parse_failed | target_limit
  error_stage <- rep(NA_character_, n)
  error_class <- rep(NA_character_, n)
  error_message <- rep(NA_character_, n)
  error_stage[!evaluated] <- "input"
  error_class[unsupported] <- "robots_unsupported_profile"
  error_class[invalid_target] <- "robots_invalid_request_target"
  error_class[input_limit] <- "robots_matcher_input_limit_exceeded"
  error_class[work_limit] <- "robots_matcher_work_limit_exceeded"
  # Since ROBO-bqfdoimn the core decides every token in RFC 9309's
  # identifier grammar, so only a token outside it, or NA, reaches this
  # status; robots_resolve_matcher_profile_v1() aborts on such a token.
  error_message[unsupported] <- paste0(
    "Robots product token is outside RFC 9309's identifier grammar (ASCII ",
    "letters, `_` or `-`), so the Bing matcher does not evaluate it."
  )
  error_message[invalid_target] <-
    "A request target could not be derived from the URL."
  # The limits are this package's, not Bing's (#145).
  error_message[input_limit] <- paste0(
    "The robots.txt file or the URL is over a size limit that robotstxtr ",
    "sets for its Bing matcher; Bing's own limits are not known."
  )
  error_message[work_limit] <- paste0(
    "Matching the URL takes more work than robotstxtr allows its Bing ",
    "matcher; Bing's own limits are not known."
  )

  list(
    matcher_status = matcher_status,
    reason = reason,
    matcher_body_truncated = native$matcher_body_truncated,
    error_stage = error_stage,
    error_class = error_class,
    error_message = error_message
  )
}

#' Map native Bing results onto the host per-row result shape
#'
#' Package-private engine-aware adapter (BI5). It runs the Bing request-target
#' extractor per row, groups rows by distinct body, evaluates them through the
#' native robotstxtbing batch binding (parse-once per distinct body), and maps
#' native columns to the normative SS10/SS11 status, reason, error, and
#' exact-byte raw-value contract. It performs no fetch and shares no parser,
#' group selector, access matcher or URL normalizer with the Google or Yandex
#' paths.
#'
#' @param bodies A list of raw vectors, one per row -- the use_rules robots body
#'   for that row (bytes verbatim). Deduped internally for parse-once batching.
#' @param urls A character vector of absolute HTTP(S) URLs, one per row (or a
#'   single value recycled).
#' @param product_tokens A character vector of robots product tokens, one per
#'   row (or a single value recycled). Passed through to
#'   `Policy::EvaluateToken` (ROBO-bqfdoimn): the recorded profiles (bingbot,
#'   adidxbot) decide as `Policy::Evaluate` does, any other token in RFC 9309's
#'   identifier grammar gets the core's generic mode, and a token outside it
#'   returns the native `unsupported_profile` outcome. That boundary is engine
#'   behavior, not an adapter allowlist.
#'
#' @return A data.frame with one row per input carrying `native_parse_status`,
#'   `native_evaluation_status`, `group_token` (the caller's token where groups
#'   naming it decided, `"*"` where the `*` groups did, else NA),
#'   `matcher_status`, `url_decision`, `reason`,
#'   `matched_line`, `matched_rule_type`, `matched_rule_value`, the
#'   `matched_rule_value_raw` list column (exact bytes / `raw(0)` / `NULL`),
#'   `matcher_input_bytes`, `matcher_body_truncated`, and
#'   `error_stage` / `error_class` / `error_message`. The distinct-body parse
#'   count is attached as the `n_parse_calls` attribute.
#' @keywords internal
#' @noRd
match_bing_v1 <- function(bodies, urls, product_tokens) {
  run_batch_matcher_v1(
    bodies, urls, matcher_token_na_as_refused_v1(product_tokens),
    bodies_class = "robotstxtr_invalid_bing_bodies",
    extract_target = bing_extract_request_target,
    native_eval = bing_evaluate_batch,
    map_status = bing_map_native_v1,
    native_columns = c(
      "native_parse_status", "native_evaluation_status", "group_token"
    )
  )
}
