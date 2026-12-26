# Redirect reach: how far each reader would have got along the redirect chain
# a fetch saw. The words are in CONTEXT.md ("Redirects"). What a reader's
# reach means for a decision belongs to resolve_policy_v1(), and its wording
# to the validator.

# RFC 9309 section 2.3.1.2: crawlers SHOULD follow at least five consecutive
# redirects. A fetch stopped before that says nothing of any reader. It is
# neither the fetch's own default (acquire_redirect_limit) nor a reader's
# limit (engine_redirect_limits_v1()), though all three can be five.
redirect_minimum_v1 <- 5L

# How many redirects each ruleset's engine follows for robots.txt, and past
# which a row stops describing what the fetch reached (ADR 0001 section 4).
# The fetch's own `redirect_limit` never depends on it.
#
# - google: five, then "treats it as a 404" [documented].
# - yandex: no documented count; five is the package's fallback. One date of
#   log evidence shows four, too little to move it.
# - bing: ten, observed on five dates (15, 19, 21, 23 and 24 December 2026);
#   past ten it crawled the host as if it had no robots.txt, on the first
#   four of them (design/crawler-fetch-probes.md).
# - rfc9309 and assumed_rfc9309: NA, no maximum. RFC 9309 section 2.3.1.2 asks
#   for at least five and only permits (MAY) giving up past them, so a
#   compliant crawler may read the file wherever the chain ends.
#
# The rows with a `reader` are the AI readers' own: claude and chatgpt were
# seen following six, gemini was not measured.
engine_redirect_limits_v1 <- function() {
  profiles <- "design/engine-profiles.md#redirect-handling"
  presets <- agent_preset_policy_source_v1()
  data.frame(
    ruleset = c("google", "yandex", "bing", "rfc9309", "assumed_rfc9309",
                "google", "google", "google"),
    reader = c(rep(NA_character_, 5L), "chatgpt", "claude", "gemini"),
    redirects_followed = c(5L, 5L, 10L, NA, NA, 6L, 6L, 5L),
    provenance = c("documented", "application_choice", "observed",
                   "application_choice", "application_choice", "observed",
                   "observed", "application_choice"),
    source = c(rep(profiles, 5L), rep(presets, 3L)),
    stringsAsFactors = FALSE
  )
}

# The limit of `ruleset`, or of an agent `reader`; NA for none.
engine_redirect_limit_v1 <- function(ruleset, reader = NULL) {
  limits <- engine_redirect_limits_v1()
  row <- if (isTRUE(reader %in% agent_preset_ids_v1())) {
    which(limits$reader == reader)
  } else {
    which(is.na(limits$reader) & limits$ruleset == ruleset)
  }
  limits$redirects_followed[[row]]
}

# The followable redirects a chain met: those followed, and the one it
# stopped at when it was not followed (acquire_chain() counts a target it
# asked for, or was refused by its address, as followed). A 3xx that names no
# target is no redirect to follow, so `no_location` adds none. Vectorized.
redirects_met_v1 <- function(redirect_count, terminal_redirect_reason) {
  stopped <- terminal_redirect_reason %in% c(
    "over_budget", "loop", "empty_authority", "downgrade", "non_http_target"
  )
  redirect_count + stopped
}

# What one chain says of one reader, from the redirects followed and why the
# chain ended. The count of redirects met is not enough: six followed and
# five followed with a sixth pending both met six. In this order:
#
# - "cut_short": the fetch's own limit stopped it before it followed five, so
#   it says nothing of any reader;
# - "past_engine_limit": the chain met more redirects than the reader
#   follows, so the reader never saw how it ended;
# - "fetch_exhausted": the fetch's own limit stopped it at a redirect the
#   reader would still follow, so what lies there is unknown;
# - "within_limit": the reader sees the chain end as the fetch did.
#
# Only an `over_budget` ending gives the first and the third.
redirect_reach_v1 <- function(redirect_count, terminal_redirect_reason,
                              ruleset, reader = NULL) {
  met <- redirects_met_v1(redirect_count, terminal_redirect_reason)
  if (!isTRUE(met > 0L)) {
    return("within_limit")
  }
  exhausted <- identical(terminal_redirect_reason, "over_budget")
  if (exhausted && redirect_count < redirect_minimum_v1) {
    return("cut_short")
  }
  if (isTRUE(met > engine_redirect_limit_v1(ruleset, reader))) {
    return("past_engine_limit")
  }
  if (exhausted) "fetch_exhausted" else "within_limit"
}

# How many redirects past five each chain met, 0 within five or for an
# unknown count: the redirect part of the document comparison's grouping key
# and its public `redirects_past_five`. No reader stops short of five, so
# chains within five read alike, and any two past five that a reader could
# tell apart differ here or in how they ended, which the key also holds. It
# counts redirects rather than grouping by what the readers make of them.
# Vectorized.
redirects_past_five_v1 <- function(redirect_count, terminal_redirect_reason) {
  past <- redirects_met_v1(redirect_count, terminal_redirect_reason) - 5L
  past[is.na(past) | past < 0L] <- 0L
  as.integer(past)
}
