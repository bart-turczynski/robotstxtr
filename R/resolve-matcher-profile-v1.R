# Construction-time resolution of a matcher-profile selector (ROBO-nvuwpktu,
# PT3; parent ROBO-pkpnvfzp).
#
# The engine contract publishes which selectors a `recorded_profiles` backend
# records (`bounded_profiles` until ROBO-bqfdoimn), but publication only helps
# a consumer who remembers to read it. sitemapr did not: its `yandex` preset
# carried "YandexBot" from the day it was written, and every URL of every
# sitemap came back indeterminate.
#
# Inspecting results cannot be the guard. Profile support is a property of the
# MATCHER, and a row need never reach the matcher: an allow_all policy returns a
# decision for a nonsensical selector without ever consulting the profile. So
# the check belongs where the configuration is built, before anything is
# fetched or evaluated -- which is what this function is for. Since the
# adapters bound the cores' generic token mode (ROBO-bqfdoimn), every token in
# RFC 9309's identifier grammar resolves, and the function says which mode it
# gets and on what evidence; only a token outside the grammar aborts.

# The condition class raised for a selector outside the grammar on a
# recorded-profiles backend, after 2.1's `robots_invalid_product_token`.
# Distinct from the per-row `error_class` values, which stay as they are: those
# describe a row that was evaluated and could not be decided, this describes a
# configuration that should never have been constructed.
robots_unresolvable_profile_class <- function() {
  "robotstxtr_unresolvable_matcher_profile"
}

# Recycle a length-1 vector to `n`, or pass a length-n vector through.
resolve_profile_recycle <- function(x, n, arg) {
  if (length(x) == 1L) {
    return(rep(x, n))
  }
  if (length(x) != n) {
    robots_abort(
      sprintf(
        "`%s` must have length 1 or %d, not %d.", arg, n, length(x)
      ),
      "robotstxtr_invalid_input"
    )
  }
  x
}

# Is `token` plausibly a crawler identity that a caller mistook for a selector?
# Only used to sharpen the error message, never to decide acceptance.
resolve_profile_looks_like_crawler <- function(token, accepted) {
  lowered <- ascii_lower(token)
  accepted <- ascii_lower(accepted)
  any(startsWith(lowered, accepted) & lowered != accepted)
}

#' Resolve a matcher-profile selector before evaluating anything
#'
#' Checks, at configuration-construction time, what the named matcher backend
#' will DO with a product token, and on what evidence, not merely that it is
#' accepted. Performs no fetch and no matching.
#'
#' A `recorded_profiles` backend (`"yandex"`, `"bing"`) publishes a closed set
#' of recorded selectors, whose group selection the vendor was observed to
#' use. Since schema revision `2026-12-07.1` every other token in RFC 9309's
#' identifier grammar (one or more ASCII letters, `_` or `-`) gets the
#' vendored core's generic token mode, `"exact_else_wildcard"`, labeled
#' `project_behavior`: the core's reading of a token no vendor crawls as, not
#' the vendor's behavior (ROBO-bqfdoimn). Before it, the backends were
#' `bounded_profiles` and such a token aborted here.
#'
#' A token outside that grammar, such as `"YandexBot/3.0"`, `"Bingbot/2.0"`,
#' `"*"` or `"123"`, is refused by [robots_evaluate_text_v1()] and
#' [robots_evaluate_url_v1()] before any core sees it, so no mode is reported
#' for it: on `"yandex"` and `"bing"` the function aborts, with the facades'
#' input message and the classes `robots_invalid_product_token` and
#' `robotstxtr_unresolvable_matcher_profile`.
#'
#' Checking the evaluation results instead is not equivalent. Profile support
#' is a property of the matcher, and a row need not reach the matcher at all —
#' an `allow_all` policy returns a decision for a nonsensical selector without
#' ever consulting the profile.
#'
#' The `robots_product_token` is a robots.txt `User-agent:` group selector, not
#' an HTTP `User-Agent` crawler identity. The distinction is easy to miss
#' because RFC 9309 treats them as one namespace, and vendors do not. On the
#' `yandex` backend `"YandexBot"`, Yandex's main indexing robot, is the
#' canonical selector, and `"Yandex"` its alias; a full identity such as
#' `"YandexBot/3.0"` is not a selector.
#'
#' @param matcher_backend A character vector of matcher backends, length one or
#'   `length(robots_product_token)`: `"google"`, `"yandex"`, `"rfc9309"`, or
#'   `"bing"`.
#' @param robots_product_token A character vector of selectors, length one or
#'   `length(matcher_backend)`.
#'
#' @return A data frame with one row per resolved selector and the columns
#'   `matcher_backend`, `robots_product_token` (the value as supplied),
#'   `token_policy`, `profile_id`, `accepted_token` (the published selector
#'   the token matched ASCII case-insensitively, as the backend spells it:
#'   `"BINGBOT"` gives `bingbot`, and the alias `"Yandex"` gives `Yandex`,
#'   not `YandexBot`; `profile_id` says which profile it selects),
#'   `group_label`, `group_selection`, `profile_revision`, and, since schema
#'   revision `2026-12-07.1`, `group_selection_provenance` and `note`.
#'
#'   On `"yandex"` and `"bing"` a recorded token fills the profile columns,
#'   with `group_selection_provenance` `"tester_observed"` and `note` `NA`. An
#'   unrecorded in-grammar token leaves `profile_id`, `accepted_token`,
#'   `group_label` and `profile_revision` `NA`, with `group_selection`
#'   `"exact_else_wildcard"` and `group_selection_provenance`
#'   `"project_behavior"`; its `note` says when the token looks like a crawler
#'   identity built on a recorded selector (`"bingbotx"`, `"YandexImages"`)
#'   that no recorded profile covers, else it is `NA`. On `"yandex"` that note
#'   adds that the generic mode skips the `Yandex` group Yandex documents
#'   between a robot's own group and `*`.
#'
#'   For a backend whose `token_policy` is not `"recorded_profiles"`
#'   (`"google"`, `"rfc9309"`) there is no set to resolve against, so every
#'   column after `token_policy` is `NA` and the token is returned unchanged.
#'   This holds for a `google` or `rfc9309` token outside the RFC 9309
#'   identifier rule too, although [robots_evaluate_text_v1()] and
#'   [robots_evaluate_url_v1()] refuse such a token on those backends.
#'
#'   `group_selection` says which groups the profile reads:
#'   `"exact_or_suffix_only"`, the groups naming it whole or followed by a dot
#'   or a digit (`adidxbot2`) and never `User-agent: *`
#'   (`adidxbot`); `"ranked_names_only"`, the groups named
#'   `YandexAdditionalBot/1.0`, else those named `YandexAdditional`,
#'   `YandexAdditionalBot` or one of five more spellings, such as
#'   `YandexAdditional/1.0`, and never `User-agent: *`
#'   (`YandexAdditionalBot`); `"exact_or_suffix_else_wildcard"`,
#'   the groups naming it whole or followed by `/`, a space, `*`, a dot or a
#'   digit (`bingbot/2.0`), else `*` (`bingbot`); `"prefix_else_wildcard"`, the
#'   groups whose value is the longest prefix of `YandexBot/3.0`, at least
#'   `Yandex` long, else `*` (`YandexBot` and `Yandex`); and
#'   `"exact_else_wildcard"`, the groups naming the token whole, else `*`
#'   (every unrecorded token). Two selectors on one backend are therefore not
#'   always interchangeable.
#'
#' @seealso [robots_engine_contract_v1()], whose `matcher_capability` publishes
#'   the same data as a table.
#' @examples
#' # YandexBot and its alias Yandex select the same profile; the Additional
#' # crawler selects groups differently.
#' robots_resolve_matcher_profile_v1(
#'   "yandex", c("YandexBot", "Yandex", "YandexAdditionalBot")
#' )
#'
#' # Selectors are compared ASCII case-insensitively; the published spelling
#' # comes back in `accepted_token`.
#' robots_resolve_matcher_profile_v1("bing", "BINGBOT")
#'
#' # A robot no profile records gets the core's generic token mode, labeled
#' # project behavior.
#' robots_resolve_matcher_profile_v1("bing", c("BingPreview", "RandomBot"))
#'
#' # A full crawler identity is not a selector: it errors rather than
#' # returning a row.
#' try(robots_resolve_matcher_profile_v1("yandex", "YandexBot/3.0"))
#'
#' # A backend without recorded profiles has no set to resolve against.
#' robots_resolve_matcher_profile_v1("google", "Googlebot")
#' @export
robots_resolve_matcher_profile_v1 <- function(matcher_backend,
                                              robots_product_token) {
  matcher_backend <- resolve_profile_check(matcher_backend, "matcher_backend")
  robots_product_token <- resolve_profile_check(
    robots_product_token, "robots_product_token"
  )

  n <- max(length(matcher_backend), length(robots_product_token))
  backends <- resolve_profile_recycle(matcher_backend, n, "matcher_backend")
  tokens <- resolve_profile_recycle(
    robots_product_token, n, "robots_product_token"
  )

  known <- engine_matchers_v1()
  unknown <- !backends %in% known
  if (any(unknown)) {
    robots_abort(
      sprintf(
        "Unknown matcher backend: %s. Known backends: %s.",
        toString(unique(backends[unknown])), toString(known)
      ),
      "robotstxtr_invalid_input"
    )
  }

  capability <- validated_backend_capability_v1()
  out <- vector("list", n)

  for (i in seq_len(n)) {
    out[[i]] <- resolve_one_matcher_profile_v1(
      backends[i], tokens[i], capability[[backends[i]]]
    )
  }

  do.call(rbind, out)
}

# The strings of `x` alone (bare_strings()).
resolve_profile_check <- function(x, arg) {
  if (!is.character(x) || anyNA(x) || length(x) == 0L) {
    robots_abort(
      sprintf("`%s` must be a non-empty character vector without NA.", arg),
      "robotstxtr_invalid_input"
    )
  }
  bare_strings(x)
}

# Resolve one (backend, token) pair against one published capability entry.
resolve_one_matcher_profile_v1 <- function(backend, token, entry) {
  profiles <- entry$supported_profiles
  row <- function(hit = NA_integer_, mode = NA_character_,
                  provenance = NA_character_, note = NA_character_) {
    profile <- function(col) {
      if (is.na(hit)) NA_character_ else profiles[[col]][hit]
    }
    data.frame(
      matcher_backend = backend,
      robots_product_token = token,
      token_policy = entry$token_policy,
      profile_id = profile("profile_id"),
      accepted_token = profile("accepted_token"),
      group_label = profile("group_label"),
      group_selection = if (is.na(hit)) mode else profile("group_selection"),
      profile_revision = profile("profile_revision"),
      group_selection_provenance = provenance,
      note = note,
      stringsAsFactors = FALSE
    )
  }

  # A backend without recorded profiles has no set of selectors to resolve
  # against. Its token grammar (`product_token_grammar`, ROBO-mtmkpwuf) is
  # screened by the v1 facades, per row; this function keeps returning the
  # row as given, claiming no mode, rather than turning that screen into an
  # error here.
  if (!identical(entry$token_policy, "recorded_profiles")) {
    return(row())
  }

  # A token outside the grammar (design/reader-token-model.md 2.1) is refused
  # before the core and never gets the generic mode, so the resolver reports
  # no mode for it: it aborts with the facades' input message and 2.1's
  # class, ahead of the unresolvable class dev/corpus/harness.R catches
  # (3.5). Every recorded selector is in the grammar, so such a token has no
  # hit; the guard runs before the lookup so an invalid-UTF-8 token aborts
  # here.
  if (!product_token_in_grammar_v1(token)) {
    robots_abort(
      product_token_error_message_v1(token),
      c("robots_invalid_product_token", robots_unresolvable_profile_class())
    )
  }

  hit <- match(ascii_lower(token), ascii_lower(profiles$accepted_token))
  if (!is.na(hit)) {
    return(row(hit = hit, provenance = "tester_observed"))
  }

  # An unrecorded in-grammar token gets the core's generic token mode
  # (ROBO-bqfdoimn): project behavior, not the vendor's. A token that
  # extends a recorded one keeps a crawler-identity hint, as its note: it
  # resolves, but to no recorded profile. On yandex such a token is a Yandex
  # family robot, so the note carries the facades' N3 or N13 caveat too.
  accepted <- profiles$accepted_token
  note <- NA_character_
  if (resolve_profile_looks_like_crawler(token, accepted)) {
    note <- paste0(
      "\"", token, "\" looks like a crawler identity but is not a recorded ",
      "profile: the generic mode decides it, `exact_else_wildcard` as ",
      "`project_behavior`. A robots.txt `User-agent:` group label is a ",
      "different namespace from an HTTP `User-Agent` header value. Recorded ",
      "selectors: ", toString(sprintf("\"%s\"", accepted)), "."
    )
    if (identical(backend, "yandex")) {
      starless <- ascii_lower(token) %in% yandex_starless_tokens_v1()
      note <- paste0(
        note, " ", reader_group_note_v1(if (starless) "N13" else "N3"), "."
      )
    }
  }
  row(mode = "exact_else_wildcard", provenance = "project_behavior",
      note = note)
}
