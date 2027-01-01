# A User-agent line that lists several crawlers, such as `GPTBot, CCBot`
# (#267). One line holds one name, so for most readers such a line names nobody,
# and Google's matcher takes the first name only. The validator warns about the
# line, and leaves out the rows that go by its names: they would take the whole
# value for one crawler. No check knows about this. validate_document_bytes()
# reads the file again with other names on that line, and keeps what is said
# both times, less the rows that miss a name which the line holds.

# --- Which lines -------------------------------------------------------------

# `line` and `value` of the lines of `agents` (validation_groups()) that have a
# user_agent_cut row and list several names.
user_agent_list_lines <- function(agents) {
  cut <- agents[agents$noted & !agents$hidden, c("line", "value"), drop = FALSE]
  cut[user_agent_lists_names(cut$value), , drop = FALSE]
}

# Whether each User-agent value lists names of different crawlers. Only `,`,
# `;` and `|` outside parentheses separate names, and each entry is judged
# alone (user_agent_entry_names()). A name after the first one has to be on the
# package's list, as the text there can be anything; the first one can be
# any product token.
user_agent_lists_names <- function(values) {
  found <- logical(length(values))
  at <- grep("[,;|]", values, useBytes = TRUE)
  found[at] <- vapply(values[at], function(value) {
    entries <- user_agent_entries(value)
    names <- user_agent_entry_names(entries)
    if (all(is.na(names[-1L]))) {
      return(FALSE)
    }
    if (is.na(names[[1L]])) {
      names[[1L]] <- user_agent_entry_token(entries[[1L]])
    }
    # `Grok Bot` and `GrokBot` are one crawler, as are `Yandex` and `YandexBot`.
    length(unique(sub("bot$", "", names[!is.na(names)]))) > 1L
  }, NA, USE.NAMES = FALSE)
  found
}

# The entries of one User-agent value, in ASCII lower case, without the blanks
# before them, and each up to its version or comment (`gptbot` for
# `GPTBot/1.0 (AI)`), less a final run of `*`.
user_agent_entries <- function(value) {
  bytes <- charToRaw(value)
  # A byte over 0x7F is part of no name; made ASCII, the text is valid anywhere.
  bytes[bytes >= as.raw(0x80)] <- as.raw(0x01)
  text <- ascii_lower(rawToChar(bytes))
  nested <- cumsum((bytes == as.raw(0x28)) - (bytes == as.raw(0x29)))
  # A `)` that closes nothing doesn't count.
  nested <- nested - pmin(cummin(nested), 0L)
  cuts <- which(bytes %in% charToRaw(",;|") & nested == 0L)
  entries <- substring(text, c(1L, cuts + 1L), c(cuts - 1L, nchar(text)))
  sub("[*]*[ \t]*$", "", sub("[/(].*$", "", sub("^[ \t]+", "", entries)))
}

# The crawler on the package's list that each of `entries` names, its
# separators left out (`grokbot` for `Grok Bot`); NA for none. The name is the
# whole entry, or its first two words or first word with other text behind.
user_agent_entry_names <- function(entries) {
  known <- constant_once("user_agent_entry_names", function() {
    user_agent_joined_name(ascii_lower(c(user_agent_cut_crawler_tokens(),
                                         crawler_token_list()$token)))
  })
  out <- rep(NA_character_, length(entries))
  for (pattern in c("^()(.*)$", "^([^ \t]+[ \t]+[^ \t]+)[ \t].*$",
                    "^([^ \t]+)[ \t].*$")) {
    name <- user_agent_joined_name(sub(pattern, "\\1\\2", entries))
    hit <- is.na(out) & name %in% known
    out[hit] <- name[hit]
  }
  out
}

user_agent_joined_name <- function(name) {
  gsub("[ \t_-]", "", name)
}

# The same for an entry that names no crawler on the list, where it starts
# with a product token; NA else, and for the words a browser's header starts
# with.
user_agent_entry_token <- function(entry) {
  word <- sub("[ \t].*$", "", entry)
  if (!grepl("^[a-z0-9_-]*[a-z][a-z0-9_-]*$", word) ||
        word %in% c("mozilla", "compatible")) {
    return(NA_character_)
  }
  user_agent_joined_name(entry)
}

# --- The warning -------------------------------------------------------------

# The user_agent_cut messages of lines that list several names: `values`, and
# `token`, what Google's matcher reads from each. The advice is left out where
# the file, of `size` bytes, could pass a reader's size limit with a line for
# each name, of all these lines together; every word counts as a name.
user_agent_list_messages <- function(values, token, size) {
  words <- unlist(strsplit(values, "[ \t,;|/]+", useBytes = TRUE))
  fits <- lines_fit_size_limits(size, paste("User-agent:", words))
  left_out <- "Rows that go by the names on this line are left out"
  paste0(
    "One User-agent line holds one crawler's name, and this one lists several ",
    "names. Google's matcher reads ",
    ifelse(nzchar(token), sprintf("only `%s`", token), "no name"), " from it. ",
    if (fits) {
      paste0("To name each crawler, write a User-agent line for each in place ",
             "of this one; that can change which rules a crawler gets. ",
             left_out, ", so validate the file again after the change.")
    } else {
      paste0(left_out, ".")
    }
  )
}

# --- The other rows ----------------------------------------------------------

# The bytes of `doc` (validation_document()) with every letter of the names on
# the User-agent lines `lines` changed, so that they name no crawler. Nothing
# moves. Each line gets a letter of its own, so that no two of them name the
# same crawler (from the 21st line on, letters repeat).
user_agent_lists_renamed <- function(doc, lines) {
  bytes <- doc$bytes
  letter <- rep_len(charToRaw("bcdfghjklmnpqrstvwxz"), length(lines))
  missing_colon <- doc$parsed$missing_colon[match(lines, doc$parsed$line)]
  for (k in seq_along(lines)) {
    line <- lines[[k]]
    raw_line <- doc$raw_lines[[line]]
    value <- google_body_raw(raw_line, line == 1L, missing_colon[[k]])
    kept <- google_body_kept(raw_line, line == 1L)
    # The value is the end of what the parser keeps of the line.
    last <- doc$lines$first_byte[[line]] - 1L + kept$skip + length(kept$bytes)
    at <- last - length(value) + seq_along(value)
    at <- at[bytes[at] %in% charToRaw(paste(c(letters, LETTERS),
                                            collapse = ""))]
    bytes[at] <- letter[[k]]
  }
  bytes
}

# Of `rows`, those that don't go by the names on the User-agent lines `lists`
# (user_agent_list_lines()): the warnings about these lines, and what
# `renamed`, the rows of user_agent_lists_renamed()'s file, says too, less
# rows_missing_names(). A rule_check_stopped row stays: it says how far the
# checks got that gave `rows`.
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
             !rows_missing_names(rows, lists$value)) |
    (rows$code == "user_agent_cut" & rows$line %in% lists$line) |
    rows$code == "rule_check_stopped"
  rows <- rows[keep, , drop = FALSE]
  rownames(rows) <- NULL
  rows
}

# Which of `rows` say what a file without a group for some crawler lacks, and
# mention a name that stands after the first one in `values`. "This file names
# `GPTBot` and not `OAI-SearchBot`" is right next to `CCBot, OAI-SearchBot`, as
# nothing reads the second name there, but it is no help.
rows_missing_names <- function(rows, values) {
  later <- unlist(lapply(values, function(value) {
    user_agent_entry_names(user_agent_entries(value)[-1L])
  }))
  at <- which(rows$code %in% c("agent_family_partial", "named_group_not_obeyed",
                               "wildcard_group_not_obeyed"))
  words <- strsplit(rows$message[at], "[^A-Za-z0-9_-]+", useBytes = TRUE)
  seq_len(nrow(rows)) %in% at[vapply(words, function(word) {
    any(user_agent_joined_name(ascii_lower(word)) %in% later[!is.na(later)])
  }, NA)]
}
