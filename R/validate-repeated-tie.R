# The part of the user_agent_repeated_group row that says who wins where one
# group allows a crawler a pattern and another blocks it (#212). The groups
# merge and Allow wins the tie, so that Disallow does nothing for this crawler.
# Where it does nothing for every crawler of its group, the row
# disallow_tied_by_allow says so, and this one adds nothing.

# The pairs of an Allow and a Disallow of `groups` with one canonical value, in
# two groups that share a crawler, as a data frame: `class`, the token class of
# the crawlers that both reach (validation_token_expander()); `allow` and
# `disallow`, rows of `groups$rules`, the first Allow of the value that such a
# crawler gets; and `group`, the later of the two groups. Only for a Disallow
# with a crawler that gets no such Allow. The "class_of" attribute gives the
# class of each token, and "with", as text, the pairs of a class and a value
# with an Allow. The rules on the lines `unread` are not read (repeat_limit()),
# which bounds the work.
group_tie_pairs <- function(groups, unread) {
  rules <- groups$rules
  at <- which(substr(rules$value, 1L, 1L) %in% c("/", "*") &
                !rules$line %in% unread)
  at <- at[!duplicated(paste(rules$group, rules$type, rules$value)[at])]
  allows <- at[rules$type[at] == "allow"]
  disallows <- at[rules$type[at] == "disallow" &
                    rules$value[at] %in% rules$value[allows]]
  allows <- allows[rules$value[allows] %in% rules$value[disallows]]
  expand <- validation_token_expander(groups)
  parts <- if (length(disallows) > 0L) {
    class_parts(rules$group[c(allows, disallows)], expand)
  }
  found <- lapply(parts, function(among) {
    a <- expand(rules$group[allows], among)
    d <- expand(rules$group[disallows], among)
    with <- paste(a$class, rules$value[allows[a$owner]])
    hit <- match(paste(d$class, rules$value[disallows[d$owner]]), with)
    pair <- data.frame(class = d$class, allow = allows[a$owner[hit]],
                       disallow = disallows[d$owner])
    apart <- rules$group[pair$allow] != rules$group[pair$disallow]
    list(pair = pair[which(apart), ], with = unique(with),
         open = pair$disallow[is.na(hit)])
  })
  pair <- do.call(rbind, c(list(data.frame(
    class = integer(), allow = integer(), disallow = integer()
  )), lapply(found, `[[`, "pair")))
  open <- unlist(lapply(found, `[[`, "open"))
  pair <- pair[pair$disallow %in% open, , drop = FALSE]
  pair$group <- pmax(rules$group[pair$allow], rules$group[pair$disallow])
  structure(pair, class_of = attr(expand, "class_of"),
            with = unlist(lapply(found, `[[`, "with")))
}

# The sentences on such pairs for the rows of repeated_group_diagnostics(), ""
# for a row with none. `rows`: a data frame of each row's crawler token (`id`,
# `*` for a global line), its `group`, whether `bing` and `yandex` merge its
# groups as Google does, and `apart`, whether one of Bing's own crawlers does
# not follow them all: such a row gets no sentence. `merged`: by User-agent
# line of `groups`, whether `bing` and `yandex` give its crawler the rules of
# its group. `readings`: a function returning rule_readings(). `names`: the
# name to show, by token. `listed`: the tokens and groups that rows count, as
# "token group". `views`: engine_views(). `truncated`: the file goes on
# after these lines, cut at max_bytes or past Google's window, so a later line
# can still allow the other crawlers. `again`: cloudflare_block_again().
repeated_tie_sentences <- function(rows, groups, unread, readings, own, merged,
                                   names, listed, views, truncated = FALSE,
                                   again = NULL) {
  out <- character(nrow(rows))
  pairs <- group_tie_pairs(groups, unread)
  if (nrow(pairs) == 0L) {
    return(out)
  }
  key <- paste(attr(pairs, "class_of")[rows$id], rows$group)
  by_row <- split(seq_len(nrow(pairs)), paste(pairs$class, pairs$group))
  at <- which(key %in% names(by_row) & !rows$apart)
  if (length(at) == 0L) {
    return(out)
  }
  read <- readings()
  others <- repeated_tie_others(groups, pairs, read, own, merged, names, views)
  out[at] <- vapply(at, function(i) {
    who <- rows[i, ]
    pair <- pairs[by_row[[key[[i]]]], , drop = FALSE]
    same <- rule_readings_same(
      read[, repeated_tie_readers(who, colnames(read)), drop = FALSE],
      pair$allow, pair$disallow
    )
    counts <- function(at) {
      paste(who$id, groups$rules$group[at]) %in% listed
    }
    pair <- pair[same & counts(pair$allow) & counts(pair$disallow), ,
                 drop = FALSE]
    if (nrow(pair) == 0L) {
      return("")
    }
    pair <- pair[order(pair$disallow), ]
    still <- if (!truncated) {
      others(pair$disallow[[1L]], who$bing, who$yandex)
    }
    repeated_tie_text(groups$rules, pair, if (who$id != "*") names[[who$id]],
                      still, limited = !(who$bing && who$yandex), again)
  }, "")
  out
}

# The columns of rule_readings() that have to agree on a pair for the row
# `who`: every engine that the row says merges the groups, and the RFC 9309
# matcher. Where one of them takes the two rules otherwise,
# disallow_tied_for_some is the row to speak.
repeated_tie_readers <- function(who, columns) {
  intersect(c("google", "rfc9309", if (who$bing) {
    c("bing", if (who$id %in% c("*", names(bing_crawler_labels))) {
      if (who$id == "*") "bingbot" else who$id
    })
  }, if (who$yandex) "yandex"), columns)
}

# Whether every reader of `read` (columns of rule_readings()) applies the rules
# `a` and `b`, rows of it, as one rule.
rule_readings_same <- function(read, a, b) {
  same <- read[a, , drop = FALSE] == read[b, , drop = FALSE]
  rowSums(is.na(same) | !same) == 0L
}

# A function of a Disallow, a row of `groups$rules`, and of whether Bing and
# Yandex count: the crawlers of its group that it still binds, as list(names,
# blocks), `blocks` where no reader that counts gives one of them an Allow or an
# empty Disallow, and the pattern can match a URL. Left out are those whose
# value Google cuts, the AI fetchers with a reader of their own, one whose
# reader gives it other rules than its groups' (own_is_apart()), and one that
# an engine that counts does not give the group.
repeated_tie_others <- function(groups, pairs, read, own, merged, names,
                                views) {
  rules <- groups$rules
  agents <- groups$agents
  agents$id <- ifelse(agents$global, "*", agents$key)
  agents$reader <- crawler_reader(agents$id)
  who <- own$named$who
  sure <- who$key[!own_is_apart(who) & who$reads > 0L]
  named <- agents$id %in% names(names) & !agents$cut & !agents$hidden &
    (agents$reader == "google" |
       agents$reader %in% c("bing", "yandex") & agents$id %in% sure)
  opened <- function(reader) {
    view <- if (reader == "google") {
      list(crawlers = data.frame(key = agents$id, group = agents$group),
           rule_group = rules$group)
    } else {
      views(reader)
    }
    # Yandex reads an empty Disallow as an Allow.
    open <- view$rule_group[rules$type == "allow" | rules$empty]
    unique(view$crawlers$key[view$crawlers$group %in% open])
  }
  class_of <- attr(pairs, "class_of")
  known <- new.env(parent = emptyenv())
  function(disallow, bing, yandex) {
    id <- paste(disallow, bing, yandex)
    if (is.null(known[[id]])) {
      at <- which(named & agents$group == rules$group[[disallow]] &
                    (merged$bing | !bing) & (merged$yandex | !yandex))
      at <- at[!duplicated(agents$id[at])]
      with <- paste(class_of[agents$id[at]], rules$value[[disallow]],
                    recycle0 = TRUE)
      at <- at[!with %in% attr(pairs, "with")]
      # One of Bing's crawlers can read the line otherwise than Bing does.
      reader <- agents$reader[at]
      column <- ifelse(agents$id[at] %in% colnames(read), agents$id[at], reader)
      at <- at[!is.na(read[disallow, column]) & (bing | reader != "bing") &
                 (yandex | reader != "yandex")]
      crawler <- agents$id[at]
      known[[id]] <- list(
        names = c(if ("*" %in% crawler) {
          "the crawlers that follow `User-agent: *`"
        }, unname(names[crawler[crawler != "*"]])),
        blocks = rule_value_sendable(rules$value[[disallow]]) &&
          !any(crawler %in% unlist(lapply(
            c("google", if (bing) c("bing", names(bing_crawler_labels)),
              if (yandex) "yandex"), opened
          )))
      )
    }
    known[[id]]
  }
}

# The sentences on the `pair`s (group_tie_pairs()) of one row, for `crawler`,
# NULL for a `*` line. `still`: repeated_tie_others() of the first one.
# `limited`: not every engine merges the groups, and the row has named those
# that do. `again`: cloudflare_block_again(), asked about a block of the whole
# site.
repeated_tie_text <- function(rules, pair, crawler, still, limited,
                              again = NULL, cap = 5L) {
  first <- pair[1L, ]
  more <- rules$line[pair$disallow[-1L]]
  names <- still$names
  hidden <- max(0L, length(names) - cap)
  root <- pair[match("/", rules$value[pair$disallow]), ]
  fix <- if (!limited && !is.null(again) && !is.na(root$disallow)) {
    again(rules$line[[root$allow]], rules$line[[root$disallow]], "/",
          if (is.null(crawler)) "those crawlers" else crawler)
  }
  paste0(
    sprintf(
      paste0("%s Allow on line %d has the same pattern as the Disallow on ",
             "line %d ('%s') and wins the tie, so that Disallow does not ",
             "block %s."),
      if (limited) "There, the" else "The", rules$line[[first$allow]],
      rules$line[[first$disallow]],
      query_parameter_cap(rules$value[[first$disallow]], 40L),
      if (is.null(crawler)) "those crawlers" else crawler
    ),
    if (length(names) > 0L) {
      sprintf(" It still %s %s.", if (still$blocks) "blocks" else "applies to",
              joined_and(utils::head(names, cap), hidden))
    },
    if (length(more) > 0L) {
      sprintf(" The %s on %s %s to an Allow in the same way.",
              if (length(more) == 1L) "Disallow" else "Disallows",
              joined_rule_lines(more),
              if (length(more) == 1L) "loses" else "lose")
    },
    if (!is.null(fix)) paste0(" ", fix)
  )
}
