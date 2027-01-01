# The unsupported_directive rows: a directive that none of the readers here
# goes by, and who does (#267). Sources, read 2027-01-01, are in
# design/engine-profiles.md, section 7c.

# The crawlers whose operators say that they follow `Crawl-delay`, by their
# names in ASCII lower case.
crawl_delay_readers <- c(
  bingbot = "Bingbot", ahrefsbot = "AhrefsBot",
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
  for_bing <- grepl("^0*([1-9]|1[0-9]|20)$", value, useBytes = TRUE)
  refused <- "Bingbot" %in% who$reads && !for_bing
  who$reads <- setdiff(who$reads, if (refused) "Bingbot")
  number <- grepl("^([0-9]+([.][0-9]*)?|[.][0-9]+)$", value,
                  useBytes = TRUE)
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
  } else if (refused) {
    paste0(ignored, ".")
  } else if (who$lost) {
    sprintf(paste0("%s. Its group names Bingbot, but Bing's matcher doesn't ",
                   "read the line as part of that group."), ignored)
  } else if (who$star) {
    sprintf(paste0("%s. Under `User-agent: *` it is for the other crawlers ",
                   "that read it%s."), ignored,
            if (for_bing) ", such as Bingbot" else "")
  } else if (who$none) {
    "No User-agent line comes before it, so it is for no crawler."
  } else {
    sprintf("%s, and its group names no other, so it slows none down.",
            ignored)
  }
  list(
    severity = if (number && (length(who$reads) > 0L || !is.na(who$unknown)))
      "info" else "warning",
    message = paste0(
      "`Crawl-delay` asks a crawler to wait between two fetches. ", message,
      if (!number) {
        " Its value is not a number of seconds."
      } else if (refused) {
        " Bingbot takes only a whole number from 1 to 20."
      }
    )
  )
}

# A function that gives, for a line, what the User-agent lines of its group
# before it say of a `Crawl-delay` there: `reads`, the crawlers named that
# follow it; `lost`, whether one names Bingbot in Google's reading of the file
# and not in Bing's; `unknown`, the first name of a crawler of which that is
# not known, NA for none; `star`, whether one is `*`; `none`, whether there is
# no such line. `groups` are validation_groups()'. Bingbot goes by the groups
# that Bing's matcher reads, which a line such as `Host:` can end. Each group
# is looked through once.
crawl_delay_names <- function(groups) {
  agents <- groups$agents
  # A version after the name is no part of it. Bytes outside ASCII name no
  # crawler listed here.
  name <- sub("/.*$", "", agents$value, useBytes = TRUE)
  ascii <- grepl("^[ -~]*$", name, useBytes = TRUE)
  key <- rep("?", length(name))
  key[ascii] <- ascii_lower(name[ascii])
  reader <- key %in% names(crawl_delay_readers)
  star <- agents$global
  ignores <- key %in% ascii_lower(validation_google_tokens()) |
    startsWith(key, "yandex")
  first <- function(hit) {
    at <- which(hit)
    at[match(agents$group, agents$group[at])]
  }
  unknown <- first(nzchar(key) & !reader & !star & !ignores)
  star <- first(star)
  others <- setdiff(names(crawl_delay_readers), "bingbot")
  reads <- lapply(others, function(x) first(key == x))
  bing <- bing_group_ids(groups)
  written <- first(key == "bingbot")
  bingbot <- agents$line[key == "bingbot"]
  bingbot <- bingbot[match(seq_len(max(bing, 0L)), bing[bingbot])]
  count <- cumsum(tabulate(agents$line, length(bing)))
  before <- function(at, i) !is.na(at[[i]]) && at[[i]] <= i
  function(line) {
    i <- count[[line]]
    if (i == 0L) {
      return(list(reads = character(), lost = FALSE, unknown = NA_character_,
                  star = FALSE, none = TRUE))
    }
    named <- vapply(reads, before, NA, i)
    bingbot_line <- if (bing[[line]] > 0L) bingbot[[bing[[line]]]] else NA
    bound <- !is.na(bingbot_line) && bingbot_line < line
    list(
      reads = c(
        if (bound) "Bingbot", unname(crawl_delay_readers[others[named]])
      ),
      lost = before(written, i) && !bound,
      unknown = if (before(unknown, i)) {
        ai_training_name(agents$name[[unknown[[i]]]])
      } else {
        NA_character_
      },
      star = before(star, i), none = FALSE
    )
  }
}

# By line of the file, the number of the group it is in for Bingbot, 0 above the
# first: a User-agent line starts one after any line that ends a run of them
# (bing_inventory_kinds()). Google's groups where Bing's parser refuses the
# file.
bing_group_ids <- function(groups) {
  kind <- groups$bing_crawlers$bingbot
  if (is.null(kind)) kind <- groups$bing
  if (is.null(kind)) {
    agents <- groups$agents
    starts <- agents$line[!duplicated(agents$group)]
    return(cumsum(tabulate(starts, groups$n_lines)))
  }
  at <- which(kind %in% c("agent", "rule", "end"))
  agent <- kind[at] == "agent"
  starts <- at[agent & !c(FALSE, agent[-length(agent)])]
  cumsum(tabulate(starts, length(kind)))
}
