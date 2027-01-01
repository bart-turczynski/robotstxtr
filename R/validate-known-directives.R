# The unsupported_directive rows: a directive that none of the readers here
# goes by, and who does (#267). Sources, read 2027-01-01, are in
# design/engine-profiles.md, section 7c.

# The crawlers whose operators say that they follow `Crawl-delay`, by their
# names in ASCII lower case. Bingbot has its own reading below.
crawl_delay_readers <- c(
  ahrefsbot = "AhrefsBot",
  ahrefssiteaudit = "AhrefsSiteAudit", mj12bot = "MJ12bot",
  pinterestbot = "Pinterestbot", semrushbot = "SemrushBot",
  claudebot = "ClaudeBot"
)

# The severity and message of the row on a line holding the directive `action`
# (an ASCII lower-case key) and `value`. `who`, a function, gives the crawlers
# its group names so far (crawl_delay_names()).
known_directive_row <- function(action, value, who) {
  if (action == "crawl-delay") {
    return(crawl_delay_row(value, who()))
  }
  if (action == "clean-param") {
    return(list(severity = "info", message = paste(
      "`Clean-param` names URL parameters that don't change a page. Only",
      "Yandex reads it, wherever it stands in the file. It blocks no URL."
    )))
  }
  if (action == "host") {
    return(list(severity = "info", message = paste(
      "`Host` named a site's main address. Only Yandex ever read it, and",
      "since March 2018 it goes by redirects instead. It blocks no URL."
    )))
  }
  list(severity = "warning", message = sprintf(
    paste("`%s` is known but ignored by this validation profile; another",
          "crawler may use it."), action
  ))
}

# An info where a crawler of the group follows the line or could, as far as is
# known here; a warning where none does, or the value is no number. Bing
# documents whole numbers from 1 to 20, and its parser refuses `1.5`.
crawl_delay_row <- function(value, who) {
  number <- crawl_delay_number(value)
  if (who$bing == "named") who$reads <- c("Bingbot", who$reads)
  ignored <- "Google's and Yandex's crawlers ignore it"
  message <- if (length(who$reads) > 0L) {
    sprintf("By %s own pages, %s it. %s.",
            if (length(who$reads) == 1L) "its operator's" else
              "their operators'",
            paste(joined_and(who$reads, 0L),
                  if (length(who$reads) == 1L) "reads" else "read"),
            ignored)
  } else if (!is.na(who$unknown)) {
    sprintf("%s. Whether `%s` reads it is not known here.", ignored,
            who$unknown)
  } else if (who$star || who$bing == "star") {
    sprintf(paste0("%s. Under `User-agent: *` it is for the other crawlers ",
                   "that read it%s."), ignored,
            if (who$bing == "star") ", such as Bingbot" else "")
  } else if (who$none && who$bing == "none") {
    "No User-agent line comes before it, so it is for no crawler."
  } else if (who$idle) {
    sprintf("%s, and its group names no other, so it slows none down.",
            ignored)
  } else {
    paste0(ignored, ".")
  }
  list(
    severity = if (number && (length(who$reads) > 0L || !is.na(who$unknown)))
      "info" else "warning",
    message = paste0(
      "`Crawl-delay` asks a crawler to wait between two fetches. ", message,
      if (!number) {
        " Its value is not a number of seconds."
      } else if (who$bing == "range") {
        " Bingbot takes only a whole number from 1 to 20."
      }
    )
  )
}

crawl_delay_number <- function(value) {
  grepl("^([0-9]+([.][0-9]*)?|[.][0-9]+)$", value, useBytes = TRUE)
}

crawl_delay_ignored <- function(key) {
  key %in% ascii_lower(validation_google_tokens()) | startsWith(key, "yandex")
}

# Index the names once per file. For each delay, `bing` comes only from
# Bingbot's view. The other readers use the User-agent lines up to this
# point in validation_groups(): known readers, the first unknown name and
# the wildcard. An empty name need not start a group for Bingbot.
crawl_delay_names <- function(groups, views) {
  agents <- groups$agents
  # A version after the name is no part of it. Bytes outside ASCII name no
  # crawler listed here.
  name <- sub("/.*$", "", agents$value, useBytes = TRUE)
  ascii <- grepl("^[ -~]*$", name, useBytes = TRUE)
  key <- rep("?", length(name))
  key[ascii] <- ascii_lower(name[ascii])
  reader <- key %in% names(crawl_delay_readers)
  star <- agents$global
  ignores <- crawl_delay_ignored(key)
  first <- function(hit) {
    at <- which(hit)
    at[match(agents$group, agents$group[at])]
  }
  # Don't quote a possible name for Bingbot from another parser.
  possible <- bing_named_crawlers(agents) == "bingbot"
  unknown <- first(nzchar(key) & !reader & !star & !ignores & !possible)
  star <- first(star)
  other <- first(nzchar(key) & !ignores)
  reads <- lapply(names(crawl_delay_readers), function(x) first(key == x))
  count <- cumsum(tabulate(agents$line, groups$n_lines))
  bing <- bing_delay_lines(views("bingbot"), groups$n_lines)
  before <- function(at, i) i > 0L && !is.na(at[[i]]) && at[[i]] <= i
  function(line) {
    i <- count[[line]]
    named <- vapply(reads, before, NA, i)
    list(
      reads = unname(crawl_delay_readers[named]),
      bing = bing[[line]],
      unknown = if (before(unknown, i)) {
        ai_training_name(agents$name[[unknown[[i]]]])
      } else {
        NA_character_
      },
      star = before(star, i), none = i == 0L,
      idle = !before(other, i) && bing[[line]] %in% c("none", "ignored")
    )
  }
}

# As in parse_text_delays(), a delay belongs to the last group that
# started before it, unless a bare User-agent closed that group. Match
# start lines directly against the groups the matcher selects for Bingbot.
# A missing parse or line leaves the answer unknown, never a fallback to
# another reader. "none" means no open group, "ignored" a group naming
# only crawlers known to ignore the directive.
bing_delay_lines <- function(view, n_lines) {
  native <- view$native
  groups <- native$groups
  other <- native$other_lines
  delay <- other$type == "crawl_delay"
  line <- other$line[delay]
  out <- rep("unknown", n_lines)
  if (!length(line)) return(out)

  closes <- bing_bare_ends(view$bare)
  at <- c(groups$line, closes)
  start <- c(groups$line, rep(NA_integer_, length(closes)))[order(at)]
  open <- c(NA_integer_, start)[findInterval(line, sort(at)) + 1L]
  out[line[is.na(open)]] <- "none"
  # A group can still hold a delay for another crawler below a nameless
  # User-agent. Don't say it slows nobody down in that case.
  agents <- groups$group_agents
  keys <- engine_names(unlist(agents, recursive = FALSE))
  other_group <- rep(groups$line, lengths(agents))[
    is.na(keys) | !crawl_delay_ignored(keys)
  ]
  out[line[open %in% setdiff(groups$line, other_group)]] <- "ignored"
  selected <- native$selected[[1L]]
  held <- open %in% selected
  if (!any(held)) return(out)

  # Selection uses named groups if any, otherwise wildcard groups.
  values <- unlist(agents[groups$line %in% selected], recursive = FALSE)
  named <- any(vapply(values, bing_agent_reading, "") == "bingbot")
  value <- parse_text_shown(other$value_raw[delay])
  whole <- grepl("^0*([1-9]|1[0-9]|20)$", value, useBytes = TRUE)
  refused <- native$diagnostics$line[native$diagnostics$code %in% c(
    "empty_crawl_delay", "invalid_crawl_delay", "crawl_delay_overflow"
  )]
  out[line[held]] <- "unknown"
  out[line[held & named & !whole & crawl_delay_number(value)]] <- "range"
  out[line[held & whole & !line %in% refused]] <- if (named) "named" else "star"
  out
}
