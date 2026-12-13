# Internal wrappers over the native robotstxtbing bindings (ROBO-yhfjsbzo,
# BI4). Not exported. They give the terse-named native routines readable,
# self-documenting signatures for tests and for the Bing matcher adapter
# (match_bing_v1(), R/match-bing-v1.R), which the `bing` backend is registered
# with since the activation slice (BI5, ROBO-qetsyvwv).
#
# Each distinct body is parsed exactly once. `bodies` is a list of raw vectors
# (the DISTINCT robots bodies, bytes preserved verbatim); `body_index` is a
# 1-based integer, one per row, selecting which body that row uses;
# `product_tokens` is a character vector of product tokens, one per row;
# `targets` is a list of raw vectors carrying the exact request-target bytes,
# one per row.
#
# Returns the native per-row result columns unchanged (see the TU header for the
# full surface), plus the scalar `n_parse_calls`, and `group_token`, the
# selection tier `Policy::EvaluateToken` reports read as the group that
# decided (selection_group_token_v1(), ROBO-bqfdoimn).
bing_evaluate_batch <- function(bodies, body_index, product_tokens, targets) {
  native <- robotstxtr_bing_eval_batch_(
    bodies = bodies,
    ids = as.integer(body_index),
    agents = as.character(product_tokens),
    targets = targets
  )
  native$group_token <- selection_group_token_v1(
    native$selection_tier, product_tokens
  )
  native
}

# How Bing's parser reads a body for each product token (robotstxtbing 0.3.0,
# ROBO-tteivedo): "bingbot" and "adidxbot", in any ASCII case, obey misspelled
# field names (bing_misspelled_fields()); every other token is "canonical".
bing_token_reading <- function(product_tokens) {
  token <- ascii_lower(as.character(product_tokens))
  token[!token %in% c("bingbot", "adidxbot")] <- "canonical"
  token
}

# The names messages give the two crawlers with a reading of their own.
bing_crawler_labels <- c(bingbot = "Bingbot", adidxbot = "AdIdxBot")

# The misspelled field names Bing's crawlers obey (robotstxtbing 0.3.0, spec
# 9.2.4; ROBO-tteivedo): `name`, in the one spelling and capitalization
# obeyed, the directive it is read as (`type`), and whether each crawler
# obeys it. Seen on two dates in Bing Webmaster Tools' tester, not in crawler
# logs. An R copy for bing_line_kinds(); test-binding-bing.R holds it to the
# parser.
bing_misspelled_fields <- function() {
  data.frame(
    name = c("Disalow", "Disallow-extra", "Dissallow", "Dissalow", "Diasllow",
             "Disallaw", "Disallowed", "Disalowed", "Disallawx",
             "User agent", "Useragent"),
    type = c(rep("disallow", 9L), rep("user-agent", 2L)),
    bingbot = TRUE,
    adidxbot = c(TRUE, TRUE, rep(FALSE, 7L), TRUE, FALSE),
    stringsAsFactors = FALSE
  )
}

# The parse inventory of each body in `bodies` (a list of raw vectors, each
# parsed once), read through robotstxtbing's
# Policy::inventory(SelectionProfile) (ROBO-clmquwuo, ROBO-tteivedo): per body
# a list with `parse_status` and, when the body parsed, `groups`, `rules`,
# `other_lines`, `diagnostics` and `selected`, the start lines of the groups
# Policy::EvaluateToken selects for each of `product_tokens` (NULL for a token
# it does not evaluate). All of them are of one `reading`
# (bing_token_reading()): the tokens' own, or, with no token, Bingbot's.
# Tokens of another reading than that one are an error: their `selected` would
# name groups the inventory does not hold. See the TU header of
# robotstxtr_bing_inventory_() for each column.
bing_parse_inventory <- function(bodies, product_tokens = character(),
                                 reading = NULL) {
  needed <- unique(bing_token_reading(product_tokens))
  if (is.null(reading)) {
    reading <- if (length(needed) == 0L) "bingbot" else needed[[1L]]
  }
  if (!all(needed %in% reading)) {
    robots_abort(
      "One Bing inventory cannot serve tokens that read the body differently.",
      "robotstxtr_bing_reading_mismatch"
    )
  }
  robotstxtr_bing_inventory_(bodies = bodies,
                             tokens = as.character(product_tokens),
                             reading = reading)
}

# Convert one absolute HTTP(S) URL to its origin-form request target using
# Bing's own byte-preserving lexical extractor, or NA_character_ on failure
# (spec section 9). Vectorized over `url` for convenience in tests. An
# unmarked URL crosses the cpp11 boundary as its bytes in a UTF-8 or C locale
# (url_native_as_utf8_v1(), ROBO-eaeawkwc).
bing_extract_request_target <- function(url) {
  vapply(
    url_native_as_utf8_v1(url),
    function(u) robotstxtr_bing_extract_request_target_(u)[[1L]],
    character(1L),
    USE.NAMES = FALSE
  )
}

# The compile-time contract identity baked into the vendored robotstxtbing
# library by the src/Makevars -D macros (spec section 5/14): the native ground
# truth the single-sourced R identity (BI5) reconciles against.
bing_native_contract_info <- function() {
  robotstxtr_bing_contract_info_()
}
