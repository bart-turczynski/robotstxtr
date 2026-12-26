# What the package's other matchers make of a User-agent value that Google's
# reads only in part, for the user_agent_cut rows (#133). Each answer is the
# matcher's own, asked of a file with that one line and a rule.

# Whether the matcher `reader` gives the crawler `token[i]` the group of a line
# whose value is `values[[i]]` (raw).
agent_value_taken <- function(reader, values, token) {
  bodies <- lapply(values, function(value) {
    c(charToRaw("User-agent: "), value, charToRaw("\nDisallow: /\n"))
  })
  allowed <- partial_allow_read(reader, bodies, seq_along(bodies),
                                rep("/", length(bodies)), token)$allowed
  !is.na(allowed) & !allowed
}

# --- `*` with more after it --------------------------------------------------

# One user_agent_cut row for each User-agent line that Google's matcher reads as
# `User-agent: *`, as white space follows its `*`, and that another matcher does
# not (`* (all robots)`, or a `*`, a space and U+00A0): there the line names no
# crawler, or another one. An info where the group has a plain `*` line too,
# which every matcher reads. `agents`: the User-agent lines Google reads
# (validation_groups()).
agent_star_tail_rows <- function(agents) {
  plain <- agents$global & agents$value == "*"
  holds_plain <- agents$group[plain]
  agents <- agents[agents$global & !plain & !agents$hidden, , drop = FALSE]
  if (nrow(agents) == 0L) {
    return(ai_training_rows())
  }
  value <- unique(agents$value)
  bytes <- lapply(value, charToRaw)
  misses <- !cbind(
    Bing = agent_value_taken("bing", bytes, rep("bingbot", length(value))),
    Yandex = agent_value_taken("yandex", bytes,
                               rep("YandexBot", length(value))),
    `RFC 9309` = agent_value_taken("rfc9309", bytes,
                                   rep("witness", length(value)))
  )
  at <- match(agents$value, value)
  found <- which(rowSums(misses)[at] > 0L)
  if (length(found) == 0L) {
    return(ai_training_rows())
  }
  agents <- agents[found, , drop = FALSE]
  who <- apply(misses[at[found], , drop = FALSE], 1L, function(miss) {
    names <- colnames(misses)[miss]
    paste0("The package's ", joined_and(names, 0L),
           if (length(names) == 1L) " matcher does" else " matchers do",
           " not, so for ", if (length(names) == 1L) "it" else "them",
           " this line does not name those crawlers.")
  })
  # Which character it is; its ASCII spelling would say nothing here.
  notes <- sub("; written in ASCII .*$", ".",
               user_agent_lookalike_notes(agents$value))
  check_rows("user_agent_cut", agents$line, paste0(
    "Google's matcher reads this User-agent value as `*`, as white space ",
    "follows the `*`, so there the group applies to every crawler that no ",
    "group names. ", who, ifelse(nzchar(notes), paste0(" ", notes), ""),
    " For a group for every crawler, write `User-agent: *` alone."
  ), severity = ifelse(agents$group %in% holds_plain, "info", "warning"))
}

# --- A crawler of Bing's or Yandex's -----------------------------------------

# The clause a user_agent_cut row ends with where the token Google's matcher
# reads is a crawler of the package's Bing or Yandex matcher (`bingbot/2.0`,
# `YandexBot/3.0`): whether that matcher gives the crawler the group by this
# line. NA for any other token. `values` are the values as written and `key` the
# tokens' merge keys.
agent_own_matcher_clause <- function(values, key) {
  out <- rep(NA_character_, length(values))
  bing <- names(bing_crawler_labels)
  yandex <- ascii_lower(yandex_supported_profiles_v1()$accepted_token)
  say <- function(at, reader, token, engine, name) {
    taken <- agent_value_taken(reader, lapply(values[at], charToRaw), token)
    ifelse(
      taken,
      sprintf(paste0("; the package's %s matcher takes this value as a name ",
                     "of %s, so there %s follows this group."),
              engine, name, name),
      sprintf(paste0("; the package's %s matcher does not take this value as ",
                     "a name of %s, so there this line does not give %s the ",
                     "group."), engine, name, name)
    )
  }
  at <- which(key %in% bing)
  if (length(at) > 0L) {
    out[at] <- say(at, "bing", key[at], "Bing",
                   unname(bing_crawler_labels[key[at]]))
  }
  at <- which(key %in% c(yandex, names(yandex_second_names)))
  if (length(at) > 0L) {
    own <- ifelse(key[at] == "yandex", "yandexbot", key[at])
    second <- match(own, names(yandex_second_names))
    own <- ifelse(is.na(second), "YandexBot", yandex_second_names[second])
    own[key[at] == "yandexadditionalbot"] <- "YandexAdditionalBot"
    out[at] <- say(at, "yandex", own, "Yandex", own)
  }
  out
}

# Names a crawler of Yandex's has besides its token, in ASCII lower case, each
# with that token.
yandex_second_names <- c(yandexadditional = "YandexAdditionalBot")

# --- RFC 9309's reading --------------------------------------------------------

# Whether a reader that holds to RFC 9309's product token ignores a line with
# each of `values`, as the package's `rfc9309` reader does.
agent_value_ignored <- function(values) {
  p <- rfc9309_reading_p_v1()[["ua_value"]]
  vapply(values, function(value) {
    is.null(rfc9309_agent_v1(charToRaw(value), p)$agent)
  }, NA, USE.NAMES = FALSE)
}
