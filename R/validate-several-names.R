# A User-agent line that lists several crawlers, such as `GPTBot, CCBot`
# (#267). One line holds one name, so for most readers such a line names nobody,
# and Google's matcher takes the first name only. The validator warns about the
# line, and leaves out the rows that go by its names: they would take the whole
# value for one crawler. No check knows about this. validate_document_bytes()
# reads the file again with other names on that line, and keeps what is said
# both times, less the rows that could still go by the line
# (rows_near_list_names()).

# --- Which lines -------------------------------------------------------------

# `line` and `value` of the lines of `agents` (validation_groups()) that have a
# user_agent_cut row and list several names.
user_agent_list_lines <- function(agents) {
  cut <- agents[agents$noted & !agents$hidden, c("line", "value"), drop = FALSE]
  cut[user_agent_lists_names(cut$value), , drop = FALSE]
}

# Whether each User-agent value lists names of different crawlers. Only `,`,
# `;` and `|` separate names (user_agent_entries() says where), and each entry
# is judged alone (user_agent_entry_names()). A name after the first one has to
# be on the package's list, as the text there can be anything; the first one
# can be any product token.
user_agent_lists_names <- function(values) {
  lists <- unique(grep("[,;|]", values, useBytes = TRUE, value = TRUE))
  entries <- user_agent_entries(lists)
  entries$name <- user_agent_entry_names(entries$text)
  later <- entries[!entries$first & !is.na(entries$name), ]
  entries <- entries[entries$value %in% later$value, ]
  at <- which(entries$first & is.na(entries$name))
  entries$name[at] <- user_agent_entry_tokens(entries[at, ], later)
  entries <- entries[!is.na(entries$name), ]
  # `Grok Bot` and `GrokBot` are one crawler, as are `Yandex` and `YandexBot`.
  entries$name <- sub("bot$", "", entries$name)
  different <- unique(entries[c("value", "name")])
  values %in% lists[tabulate(different$value, length(lists)) > 1L]
}

# The entries of User-agent values: for each, `value`, which of `values` holds
# it, whether it is the `first` one there, and its `text`, in ASCII lower case,
# without the blanks before it, and up to its version or comment (`gptbot` for
# `GPTBot/1.0 (AI)`), less a final run of `*`. A separator in a comment is part
# of the comment. One inside a word counts only between names with their
# versions (`GPTBot/1.0,CCBot`): in `https://a.test/x;CCBot` it is part of the
# URL.
user_agent_entries <- function(values) {
  # A byte over 0x7F or a control byte is part of no name; as 0x01, the text is
  # valid in any locale.
  text <- ascii_lower(gsub("[^\t -~]", "\001", values, perl = TRUE,
                           useBytes = TRUE))
  # In a comment, a backslash takes the parenthesis after it as text.
  text <- gsub("\\\\[()\\\\]", "\001", text)
  # A comment becomes one 0x02.
  nested <- grep("[(][^)]*[(]", text)
  text[nested] <- vapply(text[nested], user_agent_nested_comments, "")
  text <- sub("[(].*$", "\002", gsub("[(][^()]*[)]", "\002", text))
  words <- strsplit(text, "[ \t]+")
  of <- rep(seq_along(words), lengths(words))
  words <- user_agent_word_separators(as.character(unlist(words)))
  text <- vapply(split(words, factor(of, seq_along(text))), paste, "",
                 collapse = " ")
  entries <- strsplit(text, "[,;|]")
  of <- rep(seq_along(entries), lengths(entries))
  entries <- sub("^ +", "", as.character(unlist(entries)))
  entries <- sub("[*]* *$", "", sub("[/\002].*$", "", entries))
  data.frame(value = of, first = !duplicated(of), text = entries)
}

# `text` with each outer comment as `()` where comments hold comments. A `)`
# that closes nothing doesn't count.
user_agent_nested_comments <- function(text) {
  bytes <- charToRaw(text)
  depth <- cumsum((bytes == as.raw(0x28)) - (bytes == as.raw(0x29)))
  depth <- depth - pmin(cummin(depth), 0L)
  before <- c(0L, depth)[seq_along(depth)]
  rawToChar(bytes[depth == 0L | (depth == 1L & before == 0L)])
}

# `words` of user_agent_entries() with each separator that separates no names
# as 0x01: every one inside a word, unless only names stand between them. Such a
# name has no period, as host names do, unless it is on the package's list
# (`archive.org_bot`).
user_agent_word_separators <- function(words) {
  dotted <- grep(".", user_agent_listed_names(), fixed = TRUE, value = TRUE)
  name <- sprintf(
    "((%s)(/(v?[0-9][a-z0-9._+-]*)?)?[*]*\002*|[*]+|\002+)",
    paste(c("[a-z0-9_-]+", gsub(".", "[.]", dotted, fixed = TRUE)),
          collapse = "|")
  )
  names <- sprintf("^[,;|]*%s([,;|]+%s)*[,;|]*$", name, name)
  other <- grep("[^,;|][,;|]+[^,;|]", words)
  other <- other[!grepl(names, words[other])]
  words[other] <- gsub("(?<=[^,;|])[,;|]+(?=[^,;|])", "\001", words[other],
                       perl = TRUE)
  words
}

# The names on the package's list, in lower case.
user_agent_listed_names <- function() {
  constant_once("user_agent_listed_names", user_agent_listed_names_build)
}

user_agent_listed_names_build <- function() {
  unique(ascii_lower(c(user_agent_cut_crawler_tokens(),
                       crawler_token_list()$token)))
}

# The crawler on the package's list that each of `entries` names, its
# separators left out (`grokbot` for `Grok Bot`); NA for none. The name is the
# whole entry, or its first two words or first word with other text behind.
user_agent_entry_names <- function(entries) {
  known <- user_agent_joined_name(user_agent_listed_names())
  out <- rep(NA_character_, length(entries))
  for (pattern in c("^()(.*)$", "^([^ ]+ [^ ]+) .*$", "^([^ ]+) .*$")) {
    name <- user_agent_joined_name(sub(pattern, "\\1\\2", entries))
    hit <- is.na(out) & name %in% known
    out[hit] <- name[hit]
  }
  out
}

user_agent_joined_name <- function(name) {
  gsub("[ _-]", "", name)
}

# The same for the first entries `first` of values where they name no crawler on
# the list, but start with a product token; NA else, for the words a browser's
# header starts with, and for a word before one of the value's `later` names:
# `Yahoo Slurp` is `Slurp`.
user_agent_entry_tokens <- function(first, later) {
  word <- sub(" .*$", "", first$text)
  rest <- user_agent_joined_name(sub("^[^ ]*", "", first$text))
  none <- !grepl("^[a-z0-9_-]*[a-z][a-z0-9_-]*$", word) |
    word %in% c("mozilla", "compatible") |
    paste(first$value, rest) %in% paste(later$value, later$name)
  ifelse(none, NA_character_, user_agent_joined_name(first$text))
}

# --- The warning -------------------------------------------------------------

# The user_agent_cut messages of lines that list several names: `values`, and
# `token`, what Google's matcher reads from each. The advice is left out where
# the file, of `size` bytes (Inf for a body cut at max_bytes), could pass a
# reader's size limit with a line for each name, of all these lines together;
# every word counts as a name. In a file with a line that can end a group for
# Bingbot (`bare`), bing_bare_note takes its place.
user_agent_list_messages <- function(values, token, size, bare = FALSE) {
  words <- unlist(strsplit(values, "[ \t,;|/]+", useBytes = TRUE))
  fits <- lines_fit_size_limits(size, paste("User-agent:", words))
  lacks <- paste("This report can lack rows that go by the names on this line,",
                 "or that count crawlers")
  paste0(
    "One User-agent line holds one crawler's name, and this one lists several ",
    "names. Google's matcher reads ",
    ifelse(nzchar(token), sprintf("only `%s`", token), "no name"), " from it. ",
    if (isTRUE(bare)) {
      paste0(lacks, ". ", bing_bare_note)
    } else if (fits) {
      paste0("To name each crawler, write a User-agent line for each in place ",
             "of this one; that can change which rules a crawler gets. ",
             lacks, ", so validate the file again after the change.")
    } else {
      paste0(lacks, ".")
    }
  )
}

# --- The other rows ----------------------------------------------------------

# The bytes of `doc` (validation_document()) with every letter of the values of
# the User-agent lines `lines` changed, so that these name no crawler. Nothing
# moves. Each line gets a letter that it doesn't hold, and one of its own while
# there are any, so that no two of them name the same crawler.
user_agent_lists_renamed <- function(doc, lines) {
  bytes <- doc$bytes
  letters_raw <- charToRaw(paste(c(letters, LETTERS), collapse = ""))
  unused <- charToRaw("bcdfghjklmnpqrstvwxz")
  missing_colon <- doc$parsed$missing_colon[match(lines, doc$parsed$line)]
  for (k in seq_along(lines)) {
    line <- lines[[k]]
    raw_line <- doc$raw_lines[[line]]
    value <- google_body_raw(raw_line, line == 1L, missing_colon[[k]])
    kept <- google_body_kept(raw_line, line == 1L)
    # The value is the end of what the parser keeps of the line.
    last <- doc$lines$first_byte[[line]] - 1L + kept$skip + length(kept$bytes)
    at <- last - length(value) + seq_along(value)
    at <- at[bytes[at] %in% letters_raw]
    # In ASCII, 0x20 makes a letter lower case.
    free <- c(setdiff(unused, bytes[at] | as.raw(0x20)),
              setdiff(letters_raw[1:26], bytes[at] | as.raw(0x20)), unused,
              as.raw(0x62))
    bytes[at] <- free[[1L]]
    unused <- setdiff(unused, free[[1L]])
  }
  bytes
}

# Of `rows`, those that don't go by the names on the User-agent lines `lists`
# (user_agent_list_lines()): the warnings about these lines, and what
# `renamed`, the rows of user_agent_lists_renamed()'s file, says too, less
# rows_near_list_names(). A rule_check_stopped row stays: it says how far the
# checks got that gave `rows`. So does the one on Cloudflare's text: other rows
# are left out because it stands for them, and only whether it has a sentence on
# `Google-Extended` can depend on the names.
rows_without_lists <- function(rows, renamed, lists) {
  said <- function(rows) {
    # The first row about a cut line says how many more there are. Which one
    # that is depends on the names, and what it says of itself doesn't.
    message <- sub(
      paste0(" RFC 9309's product token holds only [^`]*`rfc9309` reader ",
             "does(, and [0-9]+ other cut User-agent lines? of this file)?[.]"),
      "", rows$message
    )
    paste(rows$line, rows$severity, rows$code, rows$directive, message,
          sep = "\n")
  }
  keep <- (said(rows) %in% said(renamed) &
             !rows_near_list_names(rows, lists$value)) |
    (rows$code == "user_agent_cut" & rows$line %in% lists$line) |
    rows$code %in% c("rule_check_stopped", "cloudflare_managed_text")
  rows <- rows[keep, , drop = FALSE]
  rownames(rows) <- NULL
  rows
}

# Which of `rows` could go by the lines with the values `values`, although they
# come out the same with other names there:
# - one that counts crawlers (messages_count_crawlers()), or sums them up. Both
#   readings take such a line for one crawler, and most readers for none.
# - one that says what the file lacks without a group for some crawler, and
#   mentions a name that stands after the first one in `values`. "This file
#   names `GPTBot` and not `OAI-SearchBot`" is right next to
#   `CCBot, OAI-SearchBot`, as nothing reads the second name there, but it is
#   no help. bing_bare_note names Bingbot in any such row, so it doesn't count.
rows_near_list_names <- function(rows, values) {
  counts <- messages_count_crawlers(rows$message) |
    grepl("crawlers this group names|not all name the same crawlers",
          rows$message, useBytes = TRUE)
  entries <- user_agent_entries(unique(values))
  later <- user_agent_entry_names(entries$text[!entries$first])
  at <- which(rows$code %in% c("agent_family_partial", "named_group_not_obeyed",
                               "wildcard_group_not_obeyed",
                               "ai_answers_blocked_training_open"))
  text <- gsub(bing_bare_note, "", rows$message[at], fixed = TRUE)
  words <- strsplit(text, "[^A-Za-z0-9_-]+", useBytes = TRUE)
  lacks <- at[vapply(words, function(word) {
    any(user_agent_joined_name(ascii_lower(word)) %in% later[!is.na(later)])
  }, NA)]
  counts | seq_len(nrow(rows)) %in% lacks
}

# Whether each of `messages` says how many more crawlers there are, as in "'A',
# 'B' and 1 more", or how many more groups or User-agent lines of theirs. Every
# other count looks different:
# - ", and 3 more", with a comma: rules, paths, characters or escapes;
# - "and 3 more lines" or "rules";
# - "lines 4, 5 and 3 more";
# - with a path before it: "blocks '/a' but not '/a?x=1' and 3 more", "opens
#   '/a' and 3 more", "'/a/' (line 5) and 3 more", "`Disallow: /a` and 3 more".
# A crawler with its line stands in backticks or without quotes.
messages_count_crawlers <- function(messages) {
  other <- paste(c(
    "\\blines? [0-9, ]*[0-9]",
    "\\b(?:blocks|opens|but not) '/[^']*'",
    "' \\(line [0-9]+[^()]*\\)",
    "`(?:Dis)?[Aa]llow: [^`]*`"
  ), collapse = "|")
  messages <- gsub(sprintf("(%s) and [0-9]+ more\\b", other), "\\1", messages,
                   perl = TRUE, useBytes = TRUE)
  grepl("(?<!,) and [0-9]+ more\\b(?! (?:lines?|rules?)\\b)", messages,
        perl = TRUE, useBytes = TRUE)
}
