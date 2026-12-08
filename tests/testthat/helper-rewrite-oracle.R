# The rewrite oracle (ROBO-rdxgnqhw, factored out by ROBO-dkkbwzur): apply a
# validator note's advice to a body, then read both bodies on the package's
# google, bing and yandex backends for every crawler and URL the bodies
# suggest. Where the advice claims identity, no decision may change; where it
# changes decisions on purpose, `expect_change` names the ones that may. A
# green oracle proves the advice is consistent with this package's backends,
# never how Bing or Yandex read a rule (the backends are partly guesses).
#
# The body is split as Google splits it: at LF, CR LF and a lone CR. Each
# engine still reads a body as written, its own way. robots_evaluate_text_v1()
# takes a string, so a body holding a NUL cannot be read here. The bing and
# yandex backends read each crawler under their own token (rw_rename()).

rw_lines <- function(body) {
  # perl: R 4.1's default engine stops splitting at a byte that is no UTF-8.
  strsplit(body, "\r\n|\r|\n", perl = TRUE, useBytes = TRUE)[[1L]]
}

# The body's lines as Google ends them, each with its own line end, so that
# pasting them back gives the body byte for byte. A rewriter edits these and
# keeps every other line's bytes, line ends included.
rw_chunks <- function(body) {
  b <- charToRaw(body)
  n <- length(b)
  if (n == 0L) {
    return(character())
  }
  lf <- which(b == as.raw(0x0a))
  cr <- which(b == as.raw(0x0d))
  ends <- sort(c(lf, cr[!(cr + 1L) %in% lf]))
  if (length(ends) == 0L || ends[[length(ends)]] < n) {
    ends <- c(ends, n)
  }
  starts <- c(1L, ends[-length(ends)] + 1L)
  vapply(seq_along(ends), function(k) rawToChar(b[starts[[k]]:ends[[k]]]), "")
}

# Lines that start a group: the key rw_split() reads is a User-agent key, in
# any spelling Google takes (rw_is_agent()). `first` as in rw_split().
rw_agent_like <- function(lines, first = TRUE) {
  rw_is_agent(rw_split(lines, first = first)$key)
}

# SP, HT, LF, VT, FF and CR: the bytes Google strips from a line, a key and a
# value (StripAsciiWhitespace, src/robots.cc).
rw_ws <- "[ \t\n\v\f\r]"

# The mark bytes at the start of `line`, whole or in part, as Google skips
# them (bom_pos in RobotsTxtParser::Parse): the longest of EF BB BF, EF BB
# and EF that `line` starts with, or "" for none.
rw_mark <- function(line) {
  b <- charToRaw(line)
  marks <- list(as.raw(c(0xef, 0xbb, 0xbf)), as.raw(c(0xef, 0xbb)),
                as.raw(0xef))
  for (mark in marks) {
    if (length(b) >= length(mark) && identical(b[seq_along(mark)], mark)) {
      return(rawToChar(mark))
    }
  }
  ""
}

# Each line's key and value as Google splits them (GetKeyAndValueFrom,
# src/robots.cc): after dropping a comment and the rw_ws bytes at each end,
# at the first colon or, on a line with none and exactly two runs of
# non-blank bytes (SP and HT are the blanks), at the blanks between them.
# The value then loses its leading rw_ws bytes, so a colon-less head takes
# them too. Only line 1 can start with a byte-order mark, so `first` says
# whether `x[[1]]` is line 1: the mark is skipped there and kept in `head`.
# `head` is a byte prefix of the line, so rw_drop() gives its value. A line
# whose key is empty (": /x") has no key, as in Google, which emits no
# directive for it. All three are NA on a line with no key.
rw_split <- function(x, first = TRUE) {
  x <- sub("(\r\n|\r|\n)$", "", x, useBytes = TRUE)
  full <- sub("#.*$", "", x, useBytes = TRUE)
  mark <- if (first && length(full) > 0L) rw_mark(full[[1L]]) else ""
  text <- full
  if (nzchar(mark)) {
    text[[1L]] <- rw_drop(full[[1L]], nchar(mark, "bytes"))
  }
  lead <- sub(paste0("^(", rw_ws, "*).*$"), "\\1", text, useBytes = TRUE)
  core <- sub(paste0(rw_ws, "*$"), "",
              sub(paste0("^", rw_ws, "*"), "", text, useBytes = TRUE),
              useBytes = TRUE)
  colon <- grepl(":", core, fixed = TRUE, useBytes = TRUE)
  bare <- !colon & grepl("^[^ \t]+[ \t]+[^ \t]+$", core, useBytes = TRUE)
  head <- rep(NA_character_, length(full))
  head[colon] <- sub(paste0("^([^:]*:", rw_ws, "*).*$"), "\\1", text[colon],
                     useBytes = TRUE)
  head[bare] <- paste0(lead[bare], sub(paste0("^([^ \t]+[ \t]+", rw_ws,
                                              "*).*$"), "\\1", core[bare],
                                       useBytes = TRUE))
  bare_key <- sub(paste0(rw_ws, "*:?", rw_ws, "*$"), "", head,
                  useBytes = TRUE)
  key <- sub(paste0("^", rw_ws, "*"), "", bare_key, useBytes = TRUE)
  # Google emits no directive for an empty key (`(*key)[0] != '\0'`).
  keyless <- !is.na(key) & !nzchar(key)
  key[keyless] <- NA_character_
  head[keyless] <- NA_character_
  if (nzchar(mark) && !is.na(head[[1L]])) {
    head[[1L]] <- paste0(mark, head[[1L]])
  }
  value <- rep(NA_character_, length(full))
  for (k in which(!is.na(head))) {
    value[[k]] <- rw_drop(full[[k]], nchar(head[[k]], "bytes"))
  }
  value <- sub(paste0(rw_ws, "*$"), "", value, useBytes = TRUE)
  list(key = key, value = value, head = head)
}

# Keys Google reads as User-agent, and as Allow or Disallow (KeyIsUserAgent,
# KeyIsAllow and KeyIsDisallow, src/robots.cc: a key that starts with one
# of the spellings).
rw_is_agent <- function(key) {
  !is.na(key) & grepl("^(user-agent|useragent|user agent)", key,
                      ignore.case = TRUE, useBytes = TRUE)
}
rw_is_rule <- function(key) {
  !is.na(key) & grepl(
    "^(allow|disallow|dissallow|dissalow|disalow|diasllow|disallaw)", key,
    ignore.case = TRUE, useBytes = TRUE
  )
}

# Every crawler named in the body (cut at the first byte outside a token),
# plus Foo and one named nowhere.
rw_tokens <- function(body) {
  s <- rw_split(rw_lines(body))
  value <- s$value[rw_is_agent(s$key)]
  value <- sub("^([A-Za-z_-]*).*$", "\\1", value, useBytes = TRUE)
  unique(c(value[nzchar(value)], "Foo", "Unnamedbot"))
}

# A path as a URL on example.com, each byte outside printable ASCII as its
# `%XX` escape.
rw_url <- function(path) {
  enc <- vapply(path, function(p) {
    paste(vapply(charToRaw(p), function(x) {
      if (x < as.raw(0x21) || x > as.raw(0x7e)) {
        sprintf("%%%02X", as.integer(x))
      } else {
        rawToChar(x)
      }
    }, ""), collapse = "")
  }, "", USE.NAMES = FALSE)
  paste0("https://example.com", enc)
}

# An Allow or Disallow value as the path the URL set holds for it: without
# `*` and `$`, led by `/`.
rw_plain <- function(value) {
  plain <- gsub("[*$]", "", value, useBytes = TRUE)
  ifelse(startsWith(plain, "/"), plain, paste0("/", plain))
}

# Every Allow and Disallow path in the body, led by `/` or `*`, as written
# (when led by `/`) and as rw_plain() gives it, a few fixed ones, and each
# with `x` and `/y` after it. Each plain path also goes with a query
# (`?x=1`, `/?x=1`) and with `&x`, so that advice which drops the query URLs
# a rule matched shows up.
rw_urls <- function(body) {
  s <- rw_split(rw_lines(body))
  value <- s$value[rw_is_rule(s$key)]
  value <- value[grepl("^[/*]", value, useBytes = TRUE)]
  plain <- rw_plain(value)
  path <- unique(c("/", "/a", "/x", "/x/y", "/y", "/z", "/X", "/x?q",
                   value[startsWith(value, "/")], plain))
  path <- unique(c(path, paste0(path, "x"), sprintf("%s/y", path),
                   paste0(plain, "?x=1"), sprintf("%s/?x=1", plain),
                   paste0(plain, "&x")))
  rw_url(path)
}

# The bing and yandex backends answer only for their own crawlers (any other
# token is an unsupported profile, with no decision), so a body's crawler is
# read there under the backend's token instead: its User-agent lines are
# renamed to it, and lines already naming that token to one named nowhere
# in either body (rw_free_name()), so that the two crawlers' groups never
# merge.
rw_selector <- c(bing = "bingbot", yandex = "Yandex")

# A name that no body in `body` (a vector) holds, matched without case: the
# one a displaced line of `selector` takes.
rw_free_name <- function(body) {
  name <- "Renamedbot"
  while (any(grepl(name, body, ignore.case = TRUE, useBytes = TRUE))) {
    name <- paste0(name, "x")
  }
  name
}

# `body` with `token`'s lines named `selector`, and `selector`'s named `free`.
rw_rename <- function(body, token, selector, free = rw_free_name(body)) {
  if (identical(ascii_lower(token), ascii_lower(selector))) {
    return(body)
  }
  # Line 1 behind a byte-order mark is renamed too; the mark stays. Today
  # the bing and yandex backends read no User-agent on such a line, so this
  # changes nothing yet; it matters once the yandex backend skips the mark
  # (ROBO-kuxdvvpi). The mark is what rw_mark() reads, whole or partial, the
  # bytes rw_split(first = TRUE) skips on line 1: it is cut here once and put
  # back at byte 0, and the rest is split with first = FALSE, so no mark is
  # skipped twice (Google skips one mark, then reads the next byte as a key).
  mark <- rw_mark(body)
  chunks <- rw_chunks(rw_drop(body, nchar(mark, "bytes")))
  s <- rw_split(chunks, first = FALSE)
  for (k in which(rw_is_agent(s$key))) {
    head <- s$head[[k]]
    rest <- rw_drop(chunks[[k]], nchar(head, "bytes"))
    name <- regmatches(rest, regexpr("^[A-Za-z_-]*", rest, useBytes = TRUE))
    new <- if (identical(ascii_lower(name), ascii_lower(token))) {
      selector
    } else if (identical(ascii_lower(name), ascii_lower(selector))) {
      free
    } else {
      next
    }
    chunks[[k]] <- paste0(head, new, rw_drop(rest, nchar(name, "bytes")))
  }
  paste0(mark, paste(chunks, collapse = ""))
}

# `x` without its first `n` bytes, whatever its encoding. Zero bytes keep `x`
# whole: b[-seq_len(0)] would be empty.
rw_drop <- function(x, n) {
  if (n == 0L) {
    return(x)
  }
  b <- charToRaw(x)
  if (n >= length(b)) "" else rawToChar(b[-seq_len(n)])
}

# One read of `body` on `engine`, kept for the next calls: each advice is
# tried in two placements, or row by row, over the same body. The last 64
# reads are kept.
rw_cache <- new.env()
rw_cache$key <- character()
rw_cache$value <- list()

rw_read <- function(body, url, token, engine) {
  key <- paste(c(engine, body, url, token), collapse = "\n\001\n")
  hit <- match(key, rw_cache$key)
  if (!is.na(hit)) {
    return(rw_cache$value[[hit]])
  }
  value <- robots_evaluate_text_v1(body, url, token, engine, engine)$results$
    url_decision
  rw_cache$key <- utils::tail(c(rw_cache$key, key), 64L)
  rw_cache$value <- utils::tail(c(rw_cache$value, list(value)), 64L)
  value
}

# The decisions on `engine` before (`was`) and after (`now`), for every
# (token, url) pair, token by token. On bing and yandex each token reads
# both bodies renamed (rw_rename()); tokens whose renamed bodies are the
# same are read once, and a pair of equal bodies is not read at all.
rw_compare <- function(body, after, tokens, urls, engine) {
  n <- length(urls)
  if (is.na(rw_selector[engine])) {
    url <- rep(urls, times = length(tokens))
    token <- rep(tokens, each = n)
    read <- function(b) rw_read(b, url, token, engine)
    return(list(was = read(body), now = read(after)))
  }
  selector <- rw_selector[[engine]]
  # One displaced name for both bodies, so that their renamed lines agree.
  free <- rw_free_name(c(body, after))
  pairs <- lapply(tokens, function(t) {
    c(rw_rename(body, t, selector, free), rw_rename(after, t, selector, free))
  })
  key <- vapply(pairs, paste, "", collapse = "\n\001\n")
  first <- match(key, key)
  read <- function(b) rw_read(b, urls, selector, engine)
  out <- lapply(unique(first), function(k) {
    if (identical(pairs[[k]][[1L]], pairs[[k]][[2L]])) {
      same <- rep("same", n)
      return(list(was = same, now = same))
    }
    list(was = read(pairs[[k]][[1L]]), now = read(pairs[[k]][[2L]]))
  })
  pick <- out[match(first, unique(first))]
  list(was = unlist(lapply(pick, `[[`, "was")),
       now = unlist(lapply(pick, `[[`, "now")))
}

# Rewrite `body` (`rewrite`, a function of the body, or the rewritten body
# itself) and compare the decisions on `engines`, for `tokens` and `urls`
# (both bodies' by default). `expect_change`, a function of (engine, token,
# url) vectors returning a logical vector, marks the decisions that may
# change; NULL means none may. Returns the decisions that changed and may
# not, as a data frame (engine, token, url, before, after), empty when the
# advice holds; its "changed" attribute holds every changed decision, so a
# test can also require the changes it expects.
rewrite_oracle <- function(body, rewrite,
                           engines = c("google", "bing", "yandex"),
                           tokens = NULL, urls = NULL, expect_change = NULL) {
  if (is.raw(body)) body <- rawToChar(body)
  after <- if (is.function(rewrite)) rewrite(body) else rewrite
  if (is.raw(after)) after <- rawToChar(after)
  if (is.null(tokens)) tokens <- unique(c(rw_tokens(body), rw_tokens(after)))
  if (is.null(urls)) urls <- unique(c(rw_urls(body), rw_urls(after)))
  url <- rep(urls, times = length(tokens))
  token <- rep(tokens, each = length(urls))
  changed <- lapply(engines, function(engine) {
    read <- rw_compare(body, after, tokens, urls, engine)
    # Every crawler gets a decision: a leg with none would compare nothing.
    stopifnot(!anyNA(read$was), !anyNA(read$now))
    k <- which(read$was != read$now)
    data.frame(engine = rep(engine, length(k)), token = token[k],
               url = url[k], before = read$was[k], after = read$now[k],
               stringsAsFactors = FALSE)
  })
  changed <- do.call(rbind, changed)
  allowed <- if (is.null(expect_change)) {
    logical(nrow(changed))
  } else {
    expect_change(changed$engine, changed$token, changed$url)
  }
  out <- changed[!allowed, , drop = FALSE]
  rownames(out) <- NULL
  attr(out, "changed") <- changed
  out
}
