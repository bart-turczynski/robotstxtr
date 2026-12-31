# The directive each reader sees on each line, including an empty User-agent
# line or a rule outside a group. Neither has to give a crawler any rules.
# Built once, on the first spelling warning that needs it.
spelling_readings <- function(doc) {
  blank <- rep("", length(doc$raw_lines))
  native <- function(reader) {
    view <- doc$views(reader)
    parsed <- view$native
    if (is.null(parsed$groups)) {
      return(NULL) # Bing refused the file.
    }
    out <- blank
    out[parsed$rules$line] <- parsed$rules$type
    # Bing lists an empty User-agent line among the other directives.
    other <- parsed$other_lines
    out[c(view$agent_line, other$line[other$type == "user_agent"])] <-
      "user-agent"
    out
  }
  rfc <- doc$views("rfc9309")$native
  rules <- c(rfc$outside, unlist(lapply(rfc$groups, `[[`, "rules"),
                                 recursive = FALSE))
  out <- blank
  out[rfc$agents] <- "user-agent"
  out[vapply(rules, `[[`, 0L, "line")] <- vapply(rules, `[[`, "", "type")
  bing <- lapply(stats::setNames(names(bing_crawler_labels),
                                 bing_crawler_labels), native)
  c(bing[lengths(bing) > 0L],
    list(Yandex = native("yandex"), "the package's RFC 9309 matcher" = out))
}

spelling_kinds <- c(allow = "an Allow rule", disallow = "a Disallow rule",
                    "user-agent" = "a User-agent line")

# A line can have both warnings. Name the readers just once, without
# inferring what the writer meant or which rules apply to a crawler.
spelling_message <- function(readings, line, type) {
  seen <- vapply(readings, `[[`, "", line)
  reads <- c("Google", names(seen)[seen == type])
  others <- names(seen)[seen != type]
  text <- sprintf("%s %s line %d as %s.", joined_and(reads, 0L),
                  if (length(reads) == 1L) "reads" else "read",
                  line, spelling_kinds[[type]])
  if (length(others) == 0L) {
    return(text)
  }
  paste(text, sub("^the ", "The ", joined_and(others, 0L)),
        if (length(others) == 1L) "does not." else "do not.")
}
