# The fetch settings of one call, as one value (#58).
#
# Every function that fetches turns its public arguments into one plain list
# and passes it whole: checked_fetch_settings() checks the arguments in the
# order the public function promises, and new_fetch_settings() builds the list.
# acquire_robots() refuses a list with a field missing, so a safety setting
# lost on the way stops the fetch instead of falling back to a default. Nothing
# on the way to a request has a default for a setting, and the list is never
# changed after it is built.

# The fields, each effective (what the fetch uses, never NULL):
# - `timeout`: the chain's total, in seconds, as the caller gave it.
# - `max_bytes`: the most decoded body bytes kept.
# - `fetch_user_agent`: the User-Agent sent.
# - `ssrf_guard`: deprecated; FALSE is a permissive policy.
# - `safety_level`: one of engine_safety_levels_v1().
# - `fetch_allow_ranges`: the CIDR ranges reopened; `character()` for none.
# - `redirect_limit`: the most redirects followed.
# - `connect_timeout`: whole seconds, never more than the total.
fetch_settings_fields <- c(
  "timeout", "max_bytes", "fetch_user_agent", "ssrf_guard", "safety_level",
  "fetch_allow_ranges", "redirect_limit", "connect_timeout"
)

# Public arguments, checked one at a time and resolved to settings. Arguments
# are evaluated as they are checked, so this order is also the order in which
# a caller's expressions run. The two comparison functions check the chain
# limits last (`limits_last = TRUE`); every other entry point checks them
# right after `timeout`.
checked_fetch_settings <- function(timeout, max_bytes, fetch_user_agent,
                                   ssrf_guard, safety_level,
                                   fetch_allow_ranges, redirect_limit,
                                   connect_timeout, limits_last) {
  timeout <- validate_timeout(timeout)
  if (!limits_last) {
    redirect_limit <- validate_redirect_limit(redirect_limit)
    connect_timeout <- validate_connect_timeout(connect_timeout)
  }
  validate_fetch_user_agent(fetch_user_agent)
  max_bytes <- validate_max_bytes(max_bytes)
  validate_ssrf_guard(ssrf_guard)
  safety_level <- validate_safety_level(safety_level)
  fetch_allow_ranges <- validate_fetch_allow_ranges(
    fetch_allow_ranges, ssrf_guard
  )
  if (limits_last) {
    redirect_limit <- validate_redirect_limit(redirect_limit)
    connect_timeout <- validate_connect_timeout(connect_timeout)
  }
  new_fetch_settings(
    timeout = timeout, max_bytes = max_bytes,
    fetch_user_agent = fetch_user_agent, ssrf_guard = ssrf_guard,
    safety_level = safety_level, fetch_allow_ranges = fetch_allow_ranges,
    redirect_limit = redirect_limit, connect_timeout = connect_timeout
  )
}

# The one constructor. It takes checked values, all of them required, and
# resolves the two whose public default is NULL. It checks no value itself:
# robots_compare_fetches() builds one list per variant from values already
# checked, and checking a range again takes hundreds of milliseconds.
new_fetch_settings <- function(timeout, max_bytes, fetch_user_agent,
                               ssrf_guard, safety_level, fetch_allow_ranges,
                               redirect_limit, connect_timeout) {
  if (is.null(fetch_user_agent)) {
    fetch_user_agent <- package_fetch_user_agent()
  }
  check_fetch_settings(list(
    timeout = timeout, max_bytes = max_bytes,
    fetch_user_agent = fetch_user_agent, ssrf_guard = ssrf_guard,
    safety_level = safety_level, fetch_allow_ranges = fetch_allow_ranges,
    redirect_limit = redirect_limit,
    connect_timeout = effective_connect_timeout(connect_timeout, timeout)
  ))
}

# A checked `connect_timeout` as the fetch uses it: whole seconds, rounded up,
# NULL for the default, and never more than the total.
effective_connect_timeout <- function(connect_timeout, timeout) {
  if (is.null(connect_timeout)) {
    connect_timeout <- acquire_connect_timeout
  }
  min(max(1, ceiling(connect_timeout)), acquire_total_timeout(timeout))
}

# `settings` unchanged when it holds exactly fetch_settings_fields, each once
# and none NULL; an error otherwise. It says nothing about the values, which
# are checked as public arguments. A failure is a defect in this package.
check_fetch_settings <- function(settings) {
  complete <- is.list(settings) &&
    length(settings) == length(fetch_settings_fields) &&
    setequal(names(settings), fetch_settings_fields) &&
    !any(vapply(settings, is.null, logical(1L)))
  if (!complete) {
    robots_abort(
      paste(
        "The fetch settings must hold every field once, with a value;",
        "nothing was requested."
      ),
      "robotstxtr_acquisition_invariant"
    )
  }
  settings
}
