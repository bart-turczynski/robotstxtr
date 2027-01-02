# Evaluator URL preprocessing for the v1 facades (ROBO-bnvdmdjr;
# design/adr/0002-evaluator-url-preprocessing.md).
#
# evaluate_rows_v1() builds one matcher URL per row from the input URL and
# hands it to the backend; the `url` column keeps the input. The extractors
# below it stay byte-transparent (BI-V2-TARGET holds at that boundary). The
# legacy functions never come here (design/PRD.md section 6.2).
#
#   "rfc3986"  RFC 3986 section 5.2.4 remove_dot_segments on the path, the
#              authority split the RFC 3986 way so userinfo is left out, the
#              fragment dropped. No byte is encoded, decoded or case-folded:
#              `%2e` is not a dot here. Input that is not a valid RFC 3986
#              URI is still evaluated; the note says why it is not.
#   "whatwg"   The WHATWG URL Standard serialization through rurl, with no
#              cherry-picking: literal and encoded dot segments removed, and
#              the encoding and host changed as the standard says. The path
#              and query are taken from rurl's result, with userinfo left
#              out and the fragment dropped. Input rurl cannot parse is
#              evaluated as given, with a note.
#   "none"     The URL as given, byte for byte.
#
# The agent readers (ROBO-uyfryhlz, renamed by ROBO-bqfdoimn) add one
# internal mode each, named after the reader and reached only through the
# facades' `reader` argument, never through `url_normalization`
# (engine_url_normalizations_v1() stays the public set). Each starts from
# "none", the URL as given, and applies only the byte steps measured for
# that surface (agent_preset_url_steps_v1()):
#
#   "claude"   uppercase the hex digits of every valid `%HH`, write the
#              escapes of agent_path_escapes_v1(), and those of a letter, a
#              digit, `-`, `_` or `~`, in the path as the plain character,
#              encode each `/` in the query as `%2F`, strip one trailing
#              `/` from a non-root path with no query or fragment, and
#              rebuild the query (agent_rebuilt_queries_v1()). It also
#              checks the URL with those escapes as written:
#              `written_url`, which match_written_form_v1() reads.
#   "chatgpt"  uppercase the hex digits of every valid `%HH`, write the same
#              escapes, and `%3B`, in the path as the plain character, a
#              `+` in the path as `%2B`, and rebuild the query by its own
#              rules.
#   "gemini"   uppercase the hex digits of every valid `%HH`, and write the
#              escapes of a letter, a digit, `-`, `.`, `_` or `~`, in the path
#              and in the query, as the plain character, but no dot segment of
#              the path (#273). The note also names a trailing `/` on a non-root
#              path and a `/` in the query.
#
# Unlike "rfc3986", these encode and case-fold bytes; unlike "whatwg", they
# never go through rurl, whose normalized form also decodes `%2E` (ADR 0002).
# Raw non-ASCII and spaces were measured 2026-11-29, and target dot
# resolution was inferred then (robots-parser-ports.md). These are not
# modeled by the current recipes; the note distinguishes that divergence
# from genuinely unmeasured inputs, such as a `//` run or userinfo.
#
# The facades' experimental `url_steps` (ROBO-kcyfplaz, ADR 0003 section 5)
# replaces a reader's list with any list from one catalog
# (url_steps_catalog_v1()), run in the catalog's fixed order: the two
# readings above as `whatwg_serialize` and `remove_dot_segments`, the agent
# steps, and `escape_high_bytes`, the opt-in Google target escape (each
# byte at or above 0x80 in the path and query as upper-case %HH, as
# MaybeEscapePattern escapes a rule). It is a research tool for learning
# what crawlers do, not a measured surface, and each row says so.
#
# Whatever the mode, every row also carries `preprocessing_disagreement`:
# whether the rfc3986 and whatwg targets decide differently, or whatwg
# cannot parse the URL, on the rows a matcher decided (url_disagreement_v1());
# NA under "rfc3986" for a URL over url_disagreement_max_bytes_v1(), and NA
# on every decided row under "none", under an agent reader and under a
# custom `url_steps` recipe, which compute nothing extra.

# The `url_normalization` value set, default first. Adding a mode means an
# entry here, a branch in preprocess_matcher_url_v1(), and a decision in
# url_disagreement_v1() on whether, and how, that mode is compared.
engine_url_normalizations_v1 <- function() {
  c("rfc3986", "whatwg", "none")
}

validate_url_normalization_v1 <- function(url_normalization) {
  modes <- engine_url_normalizations_v1()
  if (!is_one_string(url_normalization) || !url_normalization %in% modes) {
    robots_abort(
      sprintf(
        "`url_normalization` must be one of %s.",
        paste0("\"", modes, "\"", collapse = ", ")
      ),
      "robotstxtr_invalid_url_normalization"
    )
  }
  unname(url_normalization)
}

# The longest input URL, in bytes, whose whatwg form the disagreement flag
# computes under "rfc3986" ("none" computes no flag). rurl's WHATWG
# serializer grows faster than linearly on a long path with many dot
# segments (about 53 seconds for 20,000 "/seg/.." pairs, and a tenth of a
# second for a 2,040-byte one), and "rfc3986" did not ask for it. A longer
# URL is not compared: its flag is NA. "whatwg" itself serializes any
# length.
url_disagreement_max_bytes_v1 <- function() {
  2048L
}

url_disagreement_not_compared_v1 <- function() {
  sprintf(
    "not compared: URL longer than %d bytes", url_disagreement_max_bytes_v1()
  )
}

# The clients note of a decided row under "none", where the flag is never
# computed: "none" is the old reading, with nothing extra.
url_disagreement_not_compared_none_v1 <- function() {
  "not compared under url_normalization = \"none\""
}

# The clients note of a decided row under an agent reader, where the flag
# is never computed either: such a reader reads the URL as its surface was
# measured to, not as an rfc3986 or whatwg client would.
# The chatgpt and claude rows keep the text they had before gemini joined.
url_disagreement_not_compared_preset_v1 <- function(reader = "chatgpt") {
  if (identical(reader, "gemini")) {
    return("not compared under the gemini reader")
  }
  "not compared under the chatgpt or claude reader"
}

# The clients note of a decided row under a custom `url_steps` recipe,
# anything but the "rfc3986" or "whatwg" reading alone (ROBO-kcyfplaz): the
# flag compares those two readings, so for any other recipe it is not
# available, and NA must never read as agreement.
url_disagreement_not_available_custom_v1 <- function() {
  paste0(
    "not available: the url_steps recipe is neither the rfc3986 nor the ",
    "whatwg reading"
  )
}

# The URLs that both readings leave exactly as given, with no note (#168):
# "rfc3986" finds nothing to remove or to name in one, and the WHATWG
# serializer changes nothing in one. So neither has to run, one URL at a time,
# and the two forms never disagree. TRUE is a promise, FALSE only means "not
# known without reading it": every condition is stricter than it has to be.
#   scheme  http or https, in lower case
#   host    labels of lower-case ASCII letters and digits, with single hyphens
#           inside, the last one starting with a letter: no IPv4 or IPv6
#           address, no punycode, no userinfo
#   port    none, or 1 to 65535 with no leading zero, other than the scheme's
#           own default, which WHATWG leaves out
#   path    there is one; it and the query hold only characters RFC 3986 allows
#           there and the URL Standard doesn't escape there (which leaves out
#           "'" in a query), and "%" only before two hex digits
#   no "." or ".." segment, no "%2e", no fragment, and no more bytes than the
#   disagreement flag compares
# PCRE on bytes, so no locale decides what a letter is.
url_plain_v1 <- function(url) {
  known <- !is.na(url) & Encoding(url) != "bytes" &
    nchar(url, type = "bytes") <= url_disagreement_max_bytes_v1()
  known[known] <- grepl(
    paste0(
      "^http(?:(?!://[^/:]*+:80/)|s(?!://[^/:]*+:443/))://",
      "(?:[a-z0-9]++(?:-[a-z0-9]++)*+[.])*+",
      "[a-z][a-z0-9]*+(?:-[a-z0-9]++)*+",
      "(?::(?:[1-9][0-9]{0,3}|[1-5][0-9]{4}|6[0-4][0-9]{3}",
      "|65[0-4][0-9]{2}|655[0-2][0-9]|6553[0-5]))?",
      "/[A-Za-z0-9._~!$&'()*+,;=:@%/-]*+",
      "(?:[?][A-Za-z0-9._~!$&()*+,;=:@%/?-]*+)?\\z"
    ),
    url[known], perl = TRUE, useBytes = TRUE
  )
  known[known] <- !grepl(
    "%(?![0-9A-Fa-f]{2})|%2[eE]|/[.][.]?(?:[/?]|\\z)",
    url[known], perl = TRUE, useBytes = TRUE
  )
  known
}

# Both readings of the common URLs, for the whole vector in one step (#202):
# the plain ones (url_plain_v1()), and those to which the readings do only this:
#   fragment, userinfo   dropped by both
#   "." and ".."         removed by both, the same way in a path with no "%2e"
#   no path              "/" under WHATWG
#   scheme, host, port   as url_whatwg_origins_v1() gives them under WHATWG
#   raw characters       some are escaped under WHATWG (url_escape_v1())
# `known` says which URLs these are. For them `rfc3986` and `whatwg` hold the
# URL and the note that rfc3986_matcher_url_v1() and whatwg_matcher_url_v1()
# give. `alike` says where the two URLs differ only in what
# url_targets_alike_v1() folds, so that the readings never disagree: for every
# known URL without an escaped character or a host that WHATWG writes in another
# way. The other URLs are in both as given.
# `hosts`: whether to have rurl read the other hosts, which costs more than the
# RFC 3986 reading of such a URL alone.
url_readings_v1 <- function(url, hosts = TRUE) {
  as_given <- list(url = url, note = rep(NA_character_, length(url)))
  plain <- url_plain_v1(url)
  out <- list(
    known = plain, alike = plain, rfc3986 = as_given, whatwg = as_given
  )
  parts <- url_common_parts_v1(url, !plain, hosts)
  at <- parts$at
  if (length(at) == 0L) {
    return(out)
  }
  path <- parts$path
  dots <- grepl("/[.][.]?(?:/|\\z)", path, perl = TRUE, useBytes = TRUE)
  path[dots] <- vapply(path[dots], function(p) {
    string_with_mark_v1(remove_dot_segments_v1(charToRaw(p)), "bytes")
  }, "", USE.NAMES = FALSE)
  # URL Standard, section 1.3: the path and special-query percent-encode sets.
  path_escaped <- url_escape_v1(path, " \"<>^`{}")
  query_escaped <- url_escape_v1(parts$query, " \"<>'")
  escaped <- nchar(paste0(path_escaped, query_escaped), type = "bytes") !=
    nchar(paste0(path, parts$query), type = "bytes")
  changed <- escaped | dots | !nzchar(path) | parts$origin != parts$given
  notes <- url_common_notes_v1(
    url[at], !nzchar(parts$given), dots, nzchar(parts$userinfo),
    nzchar(parts$fragment), changed
  )
  rfc3986 <- paste0(parts$given, path, parts$query)
  Encoding(rfc3986) <- Encoding(url[at])
  out$known[at] <- TRUE
  out$alike[at] <- !escaped & parts$folded
  out$rfc3986$url[at] <- rfc3986
  out$rfc3986$note[at] <- notes$rfc3986
  out$whatwg$url[at] <- paste0(
    parts$origin, ifelse(nzchar(path), path_escaped, "/"), query_escaped
  )
  out$whatwg$note[at] <- notes$whatwg
  out
}

# `readings`, url_readings_v1() of some URLs, for those at `at` alone.
url_readings_of_v1 <- function(readings, at) {
  lapply(readings, function(x) {
    if (is.list(x)) lapply(x, `[`, at) else x[at]
  })
}

# The parts of the URLs among `rows` that url_readings_v1() can read, and their
# places (`at`): http or https and a host that rurl reads, or no scheme and a
# path with no "//" in it; no "%2e" before the query, no control character, no
# backslash before the query (WHATWG reads one as "/"), no space at the end or,
# without a scheme, before the fragment (WHATWG drops it), valid UTF-8, no more
# bytes than the disagreement flag compares, and no U+0085, U+2028 or U+2029:
# rurl 3.1.0 refuses one before a ":" in a URL that has a port, and 3.1.1 reads
# it.
# `given`: the scheme, host and port as written; `origin` and `folded`: what
# url_whatwg_origins_v1() says of them. Marked as bytes, so that substr() counts
# bytes.
url_common_parts_v1 <- function(url, rows, hosts) {
  at <- which(
    rows & !is.na(url) & !(Encoding(url) %in% c("bytes", "latin1")) &
      nchar(url, type = "bytes") <= url_disagreement_max_bytes_v1()
  )
  at <- at[validUTF8(url[at])]
  bytes <- url[at]
  Encoding(bytes) <- "bytes"
  found <- regexpr(
    paste0(
      "^(?![^?#]*%2[eE])(?!.*(?:\\xc2\\x85|\\xe2\\x80[\\xa8\\xa9]))",
      "(?:([Hh][Tt][Tt][Pp][Ss]?://)",
      "([A-Za-z0-9._~!$&'()*+,;=:%-]++@)?",
      "([^/?#@:\\\\\\[\\]\\x00-\\x20\\x7f]++)(:[0-9]++)?",
      "|(?=/)(?![^?#]*//)(?![^#]* #))",
      "(/[^?#\\\\\\x00-\\x1f\\x7f]*+)?",
      "([?][^#\\x00-\\x1f\\x7f]*+)?",
      "(#[^\\x00-\\x1f\\x7f]*+)?\\z(?<! )"
    ),
    bytes, perl = TRUE, useBytes = TRUE
  )
  hit <- found > 0L
  from <- attr(found, "capture.start")[hit, , drop = FALSE]
  size <- attr(found, "capture.length")[hit, , drop = FALSE]
  parts <- lapply(seq_len(7L), function(k) {
    substr(bytes[hit], from[, k], from[, k] + size[, k] - 1L)
  })
  names(parts) <- c(
    "scheme", "userinfo", "host", "port", "path", "query", "fragment"
  )
  parts$at <- at[hit]
  parts$given <- paste0(parts$scheme, parts$host, parts$port)
  parts <- c(parts, url_whatwg_origins_v1(parts, hosts))
  lapply(parts, `[`, !is.na(parts$origin))
}

# `origin`: the scheme, host and port of each URL in `parts` as WHATWG writes
# them, NA where rurl can't parse them or isn't asked (`hosts`), "" where there
# are none. In lower case and without the default port, and any host that isn't
# plain then (url_plain_v1()), such as one outside ASCII or a number, as rurl
# gives it for each distinct one. `folded`: whether lower case and the port are
# all that WHATWG changes.
url_whatwg_origins_v1 <- function(parts, hosts) {
  lower <- ascii_lower_chr_v1(paste0(parts$scheme, parts$host))
  # Not startsWith(), which would translate text marked as bytes: an error in a
  # session of several bytes per character that is not UTF-8 (#269).
  https <- grepl("^https:", lower, useBytes = TRUE)
  default <- parts$port == ifelse(https, ":443", ":80")
  lower <- paste0(lower, ifelse(default, "", parts$port))
  origin <- lower
  other <- nzchar(lower) & !url_plain_v1(paste0(lower, "/"))
  origin[other] <- NA_character_
  if (hosts && any(other)) {
    given <- paste0(parts$given[other], "/")
    Encoding(given) <- "UTF-8"
    origin[other] <- sub("/$", "", whatwg_serialize_v1(given))
  }
  list(origin = origin, folded = bytes_equal_v1(origin, lower))
}

# `x` with every byte outside ASCII, and each character of `also`, as "%HH" in
# upper case.
url_escape_v1 <- function(x, also) {
  at <- grep(paste0("[^!-~]|[", also, "]"), x, perl = TRUE, useBytes = TRUE)
  # The bytes of each string on its own: all of them as one string could be
  # longer than R allows.
  held <- unique(unlist(lapply(x[at], function(one) unique(charToRaw(one)))))
  for (byte in held[held > as.raw(0x7f) | held %in% charToRaw(also)]) {
    x[at] <- gsub(rawToChar(byte), sprintf("%%%02X", as.integer(byte)), x[at],
                  fixed = TRUE, useBytes = TRUE)
  }
  x
}

# Both notes of each URL that url_readings_v1() reads, from what each reading
# found in it: one text for each different set of answers, the classes of
# rfc3986_invalid_classes_v1() included.
url_common_notes_v1 <- function(url, relative, dots, userinfo, fragment,
                                changed) {
  set <- dots + 2L * userinfo + 4L * fragment + 8L * changed + 16L * relative
  classes <- c(" ", "[\\x80-\\xff]", "\\\\", "[\"<>^`{|}]",
               "%(?![0-9A-Fa-f]{2})")
  for (k in seq_along(classes)) {
    held <- grepl(classes[[k]], url, perl = TRUE, useBytes = TRUE)
    set <- set + 2L^(4L + k) * held
  }
  first <- which(!duplicated(set))
  rfc3986 <- vapply(first, function(i) {
    url_preprocessing_note_v1(
      invalid = rfc3986_invalid_classes_v1(charToRaw(url[[i]])),
      no_authority = if (relative[[i]]) "slash" else NA_character_,
      dots = if (dots[[i]]) "removed" else NA_character_,
      userinfo = userinfo[[i]], fragment = fragment[[i]]
    )
  }, "")
  whatwg <- vapply(first, function(i) {
    note <- whatwg_note_v1(changed[[i]], userinfo[[i]], fragment[[i]])
    lead <- if (relative[[i]]) "no authority: path read from the first /"
    paste(c(lead, note[nzchar(note)]), collapse = "; ")
  }, "")
  whatwg[!nzchar(whatwg)] <- NA_character_
  place <- match(set, set[first])
  list(rfc3986 = rfc3986[place], whatwg = whatwg[place])
}

# One matcher URL and one note per row, under the selected mode, and the
# rfc3986 target the disagreement flag compares. The whatwg form is
# computed here only under "whatwg", for every row; under "rfc3986"
# url_disagreement_v1() computes it for the rows it compares (`whatwg_url`
# and `whatwg_failed` are then NULL). Under "none" nothing is computed: the
# URL is read as given and the flag is not compared. Under an agent reader's
# mode only that reader's byte steps run, and the flag is not compared
# either.
# NA and empty URLs pass as they are, with no note, in every mode.
#
# `url_steps` (ROBO-kcyfplaz), validated and in catalog order, replaces the
# list the mode stands for (url_steps_default_v1()). A list equal to it
# changes nothing, so the mode runs exactly as without one. The "rfc3986"
# or "whatwg" reading alone runs as that mode, the flag included, and any
# other list as "custom", whose flag is not available. Either way each row's
# note ends with the custom-recipe notice, which takes the place of an agent
# reader's evidence note.
# Deduplicate a character vector preserving exact bytes, Encoding() marks, and
# NA positions (ROBO-uswkqmkk). Two rows share a cache slot only when they have
# the same Encoding() mark and identical bytes, so latin1 and UTF-8 twins never
# collapse into each other.
url_dedup_v1 <- function(url) {
  n <- length(url)
  if (n <= 1L) {
    return(list(unique = url, map = seq_len(n)))
  }
  enc <- Encoding(url)
  encs <- unique(enc)
  if (length(encs) == 1L) {
    u <- unique(url)
    return(list(unique = u, map = match(url, u)))
  }
  parts <- vector("list", length(encs))
  map <- integer(n)
  offset <- 0L
  for (k in seq_along(encs)) {
    g <- which(enc == encs[[k]])
    ug <- unique(url[g])
    parts[[k]] <- ug
    map[g] <- offset + match(url[g], ug)
    offset <- offset + length(ug)
  }
  list(unique = unlist(parts, use.names = FALSE), map = map)
}

preprocess_matcher_url_v1 <- function(url, url_normalization,
                                      url_steps = NULL, decision_only = FALSE) {
  url <- url_native_as_utf8_v1(url)
  dedup <- url_dedup_v1(url)
  u <- dedup$unique
  map <- dedup$map
  out <- preprocess_matcher_url_unique_v1(
    u, url_normalization, url_steps, decision_only = decision_only
  )
  if (identical(map, seq_along(url))) {
    out$unique_url <- u
    out$unique_map <- map
    return(out)
  }
  expand <- function(x) if (is.null(x)) NULL else x[map]
  list(
    url = url,
    url_normalization = out$url_normalization,
    matcher_url = out$matcher_url[map],
    note = out$note[map],
    rfc3986_url = expand(out$rfc3986_url),
    whatwg_url = expand(out$whatwg_url),
    whatwg_failed = expand(out$whatwg_failed),
    alike = expand(out$alike),
    readings = out$readings,
    written_url = expand(out$written_url),
    written_note = expand(out$written_note),
    unique_url = u,
    unique_map = map
  )
}

preprocess_matcher_url_unique_v1 <- function(url, url_normalization,
                                             url_steps = NULL,
                                             decision_only = FALSE) {
  if (!is.null(url_steps) &&
        !identical(url_steps, url_steps_default_v1(url_normalization))) {
    return(preprocess_custom_steps_v1(url, url_steps, decision_only))
  }
  if (url_normalization %in% agent_preset_ids_v1()) {
    selected <- agent_matcher_urls_v1(url, url_normalization)
    return(list(
      url = url, url_normalization = url_normalization,
      matcher_url = selected$url, note = selected$note,
      rfc3986_url = NULL, whatwg_url = NULL, whatwg_failed = NULL,
      written_url = selected$written_url, written_note = selected$written_note
    ))
  }
  none <- identical(url_normalization, "none")
  # With WHATWG selected, only the comparison needs a second RFC 3986
  # reading, and with RFC 3986 selected, only that needs a WHATWG one. WHATWG's
  # own scheme-less fallback stays in its primary path.
  rfc3986_only <- decision_only && url_normalization == "rfc3986"
  readings <- if (!none) url_readings_v1(url, hosts = !rfc3986_only)
  rfc3986 <- if (!none && (!decision_only || rfc3986_only)) {
    rfc3986_matcher_urls_v1(url, readings)
  }
  whatwg <- if (identical(url_normalization, "whatwg")) {
    whatwg_matcher_urls_v1(url, readings)
  }
  selected <- switch(
    url_normalization,
    rfc3986 = rfc3986,
    whatwg = whatwg,
    none = list(url = url, note = rep(NA_character_, length(url)))
  )
  list(
    url = url, url_normalization = url_normalization,
    matcher_url = selected$url, note = selected$note,
    rfc3986_url = rfc3986$url, whatwg_url = whatwg$url,
    whatwg_failed = whatwg$failed, alike = readings$alike,
    readings = readings
  )
}

# preprocess_matcher_url_unique_v1() for a `url_steps` list of the caller's.
preprocess_custom_steps_v1 <- function(url, url_steps, decision_only) {
  notice <- url_steps_notice_v1(url_steps)
  reading <- url_steps_reading_v1(url_steps)
  if (!is.null(reading)) {
    out <- preprocess_matcher_url_unique_v1(
      url, reading, decision_only = decision_only
    )
    out$note <- url_note_with_notice_v1(out$note, url, notice)
    return(out)
  }
  selected <- custom_matcher_urls_v1(url, url_steps, notice)
  list(
    url = url, url_normalization = "custom",
    matcher_url = selected$url, note = selected$note,
    rfc3986_url = NULL, whatwg_url = NULL, whatwg_failed = NULL
  )
}

rfc3986_matcher_urls_v1 <- function(url, readings = url_readings_v1(url)) {
  out <- readings$rfc3986$url
  note <- readings$rfc3986$note
  for (i in which(!is.na(url) & nzchar(url) & !readings$known)) {
    row <- rfc3986_matcher_url_v1(url[[i]])
    out[[i]] <- row$url
    note[[i]] <- row$note
  }
  list(url = out, note = note)
}

# ---- "whatwg" ---------------------------------------------------------------

# The URL as UTF-8 for rurl, never read through the native encoding: a
# latin1-marked string is converted from latin1, and any other string is
# taken as the bytes it holds (rurl reads them as UTF-8 whatever their
# mark). Bytes that are not valid UTF-8 give NA, which rurl cannot parse
# either (rurl would otherwise read them as U+FFFD).
url_utf8_for_rurl_v1 <- function(url) {
  latin <- Encoding(url) == "latin1"
  out <- url
  out[latin] <- enc2utf8(url[latin])
  as_bytes <- which(!latin)
  out[as_bytes[!validUTF8(url[as_bytes])]] <- NA_character_
  out
}

# `f(x)` once over the distinct values of `x`, NA where it gives none. When
# the vector call errors or returns the wrong length, each value is tried
# on its own, so one bad URL fails alone.
rurl_each_v1 <- function(x, f) {
  call <- function(v) {
    out <- catch_error(as.character(f(v)), function(e) NULL)
    if (length(out) == length(v)) out else NULL
  }
  distinct <- unique(x[!is.na(x)])
  done <- call(distinct)
  if (is.null(done)) {
    done <- vapply(distinct, function(v) {
      one <- call(v)
      if (is.null(one)) NA_character_ else one
    }, "", USE.NAMES = FALSE)
  }
  done[match(x, distinct)]
}

# The placeholder origin a URL with no scheme is serialized on: the path
# and query "rfc3986" splits from it are appended to this string (never
# resolved, so a path starting with "//" stays a path).
whatwg_placeholder_origin_v1 <- function() {
  "http://h.invalid"
}

# rurl's WHATWG serialization of each URL, NA where it cannot parse one, with
# the escapes of the query as written (whatwg_query_case_v1()).
whatwg_serialize_v1 <- function(url) {
  input <- url_utf8_for_rurl_v1(url)
  out <- rep(NA_character_, length(url))
  ok <- which(!is.na(input))
  out[ok] <- rurl_each_v1(input[ok], function(v) {
    rurl::serialize_url(v, standard = "whatwg")
  })
  escaped <- which(
    !is.na(out) & grepl("^[^?#]*[?][^#]*%", input, useBytes = TRUE)
  )
  out[escaped] <- vapply(escaped, function(i) {
    whatwg_query_case_v1(input[[i]], out[[i]])
  }, "")
  out
}

# `serialized`, rurl's serialization of `input`, with the letters after a `%`
# in its query as the input spells them (#142): rurl up to 3.1.1 at least
# writes them in upper case. The URL Standard leaves a `%` and what follows
# alone, and escapes only the bytes of its special-query percent-encode set
# (section 1.3). So the query is made here from the input's, and used where
# it differs from rurl's in the case of letters alone.
whatwg_query_case_v1 <- function(input, serialized) {
  # The parser drops tabs and line breaks, and blanks at the end.
  given <- gsub("[\t\n\r]", "", input, useBytes = TRUE)
  given <- url_query_bytes_v1(sub("[\001-\040]+$", "", given, useBytes = TRUE))
  escape <- given <= as.raw(0x20) | given > as.raw(0x7e) |
    given %in% charToRaw("\"#<>'")
  spelled <- rawToChar(given, multiple = TRUE)
  spelled[escape] <- sprintf("%%%02X", as.integer(given[escape]))
  spelled <- charToRaw(paste(spelled, collapse = ""))
  bytes <- charToRaw(serialized)
  old <- url_query_bytes_v1(serialized)
  if (!identical(ascii_lower_raw_v1(spelled), ascii_lower_raw_v1(old))) {
    return(serialized)
  }
  # The same length, so the same places.
  start <- match(charToRaw("?"), bytes)
  bytes[start + seq_along(old)] <- spelled
  out <- rawToChar(bytes)
  Encoding(out) <- Encoding(serialized)
  out
}

# The bytes between the first "?" of `url` and its "#".
url_query_bytes_v1 <- function(url) {
  bytes <- charToRaw(sub("#.*$", "", url, useBytes = TRUE))
  bytes[-seq_len(match(charToRaw("?"), bytes, nomatch = length(bytes)))]
}

# A URL with no scheme, split exactly as "rfc3986" splits it
# (url_target_parts_v1()). NULL when that path does not start with "/" (it
# is then read as "rfc3986" reads it); else the split of its UTF-8 bytes
# (the delimiters are ASCII, so it splits where the input does), and the
# placeholder URL to serialize. A URL that is not valid UTF-8, its lead
# included, has no placeholder URL (NA) and so fails, as rurl fails on any
# other such URL.
whatwg_schemeless_input_v1 <- function(url) {
  input <- url_bytes_v1(url)
  target <- url_target_parts_v1(input$bytes)
  if (length(target$path) == 0L || target$path[[1L]] != as.raw(0x2f)) {
    return(NULL)
  }
  utf8 <- url_utf8_for_rurl_v1(url)
  if (is.na(utf8)) {
    return(list(target = target, wrapped = NA_character_))
  }
  target <- url_target_parts_v1(charToRaw(utf8))
  tail <- string_with_mark_v1(c(target$path, target$query), "UTF-8")
  list(
    target = target, encoding = "UTF-8",
    wrapped = paste0(whatwg_placeholder_origin_v1(), tail)
  )
}

whatwg_matcher_urls_v1 <- function(url, readings = url_readings_v1(url)) {
  out <- readings$whatwg$url
  note <- readings$whatwg$note
  failed <- rep(FALSE, length(url))
  todo <- which(!is.na(url) & nzchar(url) & !readings$known)
  # No scheme as url_split_rfc3986_v1() reads one: no ":" after at least
  # one byte and before the first "/", "?" or "#".
  relative <- !grepl("^[^:/?#]+:", url[todo], useBytes = TRUE)
  rel <- vector("list", length(todo))
  input <- url[todo]
  for (k in which(relative)) {
    rel[k] <- list(whatwg_schemeless_input_v1(input[[k]]))
    if (!is.null(rel[[k]])) {
      input[[k]] <- rel[[k]]$wrapped
    }
  }
  serialized <- whatwg_serialize_v1(input)
  for (k in seq_along(todo)) {
    i <- todo[[k]]
    row <- if (relative[[k]] && is.null(rel[[k]])) {
      rfc3986_matcher_url_v1(url[[i]])
    } else if (is.na(serialized[[k]])) {
      failed[[i]] <- TRUE
      list(url = url[[i]], note = "not a valid WHATWG URL: evaluated as given")
    } else if (relative[[k]]) {
      whatwg_schemeless_matcher_url_v1(url[[i]], serialized[[k]], rel[[k]])
    } else {
      whatwg_matcher_url_v1(url[[i]], serialized[[k]])
    }
    out[[i]] <- row$url
    note[[i]] <- row$note
  }
  list(url = out, note = note, failed = failed)
}

# One URL with no scheme under "whatwg": the lead "rfc3986" keeps, then the
# serialized path and query; the fragment is dropped as "rfc3986" drops it.
# A serialized path that starts with "//" where the input path did not, after
# a lead with no authority, would read as an authority the input lacks, so
# the input is evaluated as given, as "rfc3986" guards its own removal. A
# path that already started with "//" is serialized as usual.
whatwg_schemeless_matcher_url_v1 <- function(url, serialized, rel) {
  parts <- url_split_rfc3986_v1(charToRaw(serialized))
  target <- rel$target
  no_authority <- if (identical(target$no_authority, "slash")) {
    "no authority: path read from the first /"
  }
  created <- path_starts_with_slashes_v1(parts$path) &&
    !path_starts_with_slashes_v1(target$path)
  if (!target$has_authority && created) {
    return(list(url = url, note = paste(c(
      no_authority,
      "WHATWG serialization left in place: it would start the path with //"
    ), collapse = "; ")))
  }
  rebuilt <- c(target$lead, parts$path, parts$query)
  note <- c(
    no_authority,
    if (target$userinfo) "userinfo removed",
    if (!identical(rebuilt, c(target$lead, target$path, target$query))) {
      "WHATWG URL serialization changed the URL"
    },
    if (target$fragment) "fragment dropped"
  )
  joined <- paste(note, collapse = "; ")
  list(
    url = string_with_mark_v1(rebuilt, rel$encoding),
    note = if (length(note) == 0L) NA_character_ else joined
  )
}

# scheme, "//" and host[:port] when there is an authority, then the path and
# the query: the URL a backend receives, userinfo and fragment left out.
url_rebuild_v1 <- function(parts) {
  host <- if (parts$has_authority) {
    c(charToRaw("//"), url_host_port_v1(parts$authority))
  }
  c(parts$scheme, host, parts$path, parts$query)
}

# One URL under "whatwg", from rurl's serialization of it: the rebuilt URL
# and its note. The note compares the rebuilt URL with the input read the
# same way (userinfo and fragment left out), so it names what the
# serialization changed apart from those two.
whatwg_matcher_url_v1 <- function(url, serialized) {
  input <- charToRaw(url)
  parts <- url_split_rfc3986_v1(charToRaw(serialized))
  rebuilt <- url_rebuild_v1(parts)
  if (identical(rebuilt, input)) {
    return(list(url = url, note = NA_character_))
  }
  given <- url_split_rfc3986_v1(input)
  userinfo <- given$has_authority &&
    !identical(url_host_port_v1(given$authority), given$authority)
  changed <- !identical(rebuilt, url_rebuild_v1(given))
  list(
    url = rawToChar(rebuilt),
    note = whatwg_note_v1(changed, userinfo, given$fragment)
  )
}

# The note of a URL under "whatwg": whether the serialization changed it, and
# what was left out of it.
whatwg_note_v1 <- function(changed, userinfo, fragment) {
  paste(c(
    if (changed) "WHATWG URL serialization changed the URL",
    if (userinfo) "userinfo removed",
    if (fragment) "fragment dropped"
  ), collapse = "; ")
}

# ---- the disagreement flag ---------------------------------------------------

# The client families on each side of the flag (ADR 0002, client survey of
# 2026-11-19, curl boundary from curl 8.13.0's changelog). Clients that send
# the URL unchanged are on neither side: the flag compares two forms.
url_client_families_v1 <- function() {
  c(
    rfc3986 = "wget 1.25, curl/libcurl < 8.13.0",
    whatwg = "Chrome 157, Node 26 fetch, curl/libcurl >= 8.13.0"
  )
}

# The client families on each side when raw bytes at or above 0x80, escaped
# upper case, alone separate the forms, per component (ROBO-omdhzehf;
# design/target-encoding-matrix.md, client survey of 2026-11-23). Python
# refuses such a URL and is on neither side; Java is listed only because a
# row with a combining mark (Java writes NFC) is never named.
url_escape_families_v1 <- function() {
  list(
    path = c(
      rfc3986 = paste0(
        "raw bytes in the path, as no surveyed client sends them; ",
        "curl/libcurl escape them lower case"
      ),
      whatwg = paste0(
        "raw bytes in the path escaped upper case as in: wget 1.25, ",
        "Go 1.27, Java 21, Node 26 fetch, Chrome 157"
      )
    ),
    query = c(
      rfc3986 = "raw bytes in the query as in: curl/libcurl, Go 1.27",
      whatwg = paste0(
        "raw bytes in the query escaped upper case as in: wget 1.25, ",
        "Java 21, Node 26 fetch, Chrome 157"
      )
    )
  )
}

# Whether two character vectors (no NA) hold the same bytes, element by
# element.
bytes_equal_v1 <- function(a, b) {
  vapply(seq_along(a), function(i) {
    identical(charToRaw(a[[i]]), charToRaw(b[[i]]))
  }, logical(1L))
}

# `bytes` with A-Z folded to a-z.
ascii_lower_raw_v1 <- function(bytes) {
  upper <- bytes >= as.raw(0x41) & bytes <= as.raw(0x5a)
  bytes[upper] <- as.raw(as.integer(bytes[upper]) + 32L)
  bytes
}

# `path` with each complete segment that is, ASCII case folded, "%2e" read
# as "." and ".%2e", "%2e." or "%2e%2e" read as "..". A segment holding an
# encoded dot among other bytes ("a%2eb") stays as it is.
url_decode_dot_segments_v1 <- function(path) {
  edges <- c(0L, which(path == as.raw(0x2f)), length(path) + 1L)
  out <- vector("list", 2L * (length(edges) - 1L))
  for (k in seq_len(length(edges) - 1L)) {
    from <- edges[[k]] + 1L
    to <- edges[[k + 1L]] - 1L
    segment <- if (to >= from) path[from:to] else raw(0)
    if (length(segment) >= 3L && length(segment) <= 6L) {
      key <- rawToChar(ascii_lower_raw_v1(segment))
      if (identical(key, "%2e")) {
        segment <- charToRaw(".")
      } else if (key %in% c(".%2e", "%2e.", "%2e%2e")) {
        segment <- charToRaw("..")
      }
    }
    out[[2L * k - 1L]] <- if (k > 1L) as.raw(0x2f)
    out[[2L * k]] <- segment
  }
  unlist(out, use.names = FALSE)
}

# `x` with A-Z folded to a-z, on bytes, so a string that is not valid in
# the session's encoding is never translated.
ascii_lower_chr_v1 <- function(x) {
  for (k in seq_along(LETTERS)) {
    x <- gsub(LETTERS[[k]], letters[[k]], x, fixed = TRUE, useBytes = TRUE)
  }
  x
}

# The parts of each target, split in one vectorized call (RFC 3986
# Appendix B, as url_split_rfc3986_v1() reads it; a target has no
# fragment), with the differences no matcher reads apart folded: the scheme
# and host in ASCII lower case, a default port (80 for http, 443 for https)
# dropped, an empty path after an authority read as "/". A latin1 target is
# compared in UTF-8, as its twin.
url_target_keys_v1 <- function(url) {
  latin <- Encoding(url) == "latin1"
  url[latin] <- enc2utf8(url[latin])
  pattern <- "^(([^:/?#]+):)?(//([^/?#]*))?([^?#]*)(\\?[^#]*)?"
  m <- regmatches(url, regexec(pattern, url, useBytes = TRUE))
  m <- matrix(unlist(m, use.names = FALSE), ncol = 7L, byrow = TRUE)
  scheme <- ascii_lower_chr_v1(m[, 2L])
  authority <- nzchar(m[, 4L])
  host <- ascii_lower_chr_v1(sub("^.*@", "", m[, 5L], useBytes = TRUE))
  http <- scheme == "http:"
  host[http] <- sub(":80$", "", host[http], useBytes = TRUE)
  https <- scheme == "https:"
  host[https] <- sub(":443$", "", host[https], useBytes = TRUE)
  path <- m[, 6L]
  path[authority & !nzchar(path)] <- "/"
  list(
    scheme = scheme, authority = authority, host = host, path = path,
    query = m[, 7L]
  )
}

# Whether each pair of targets differs only in what url_target_keys_v1()
# folds, so no second matcher pass is needed.
url_targets_alike_v1 <- function(a, b) {
  if (length(a) == 0L) {
    return(logical(0))
  }
  ka <- url_target_keys_v1(a)
  kb <- url_target_keys_v1(b)
  ka$scheme == kb$scheme & ka$authority == kb$authority &
    ka$host == kb$host & ka$path == kb$path & ka$query == kb$query
}

# Whether the two forms differ only through encoded dot segments: the
# INPUT's path, its complete encoded dot segments read as dots, then run
# through the rfc3986 removal (RFC 3986 section 5.2.4), with its query,
# equals the whatwg path and query, under the same lead
# (url_target_parts_v1(), as url_lead_key_v1() folds it). The input, not
# the rfc3986 target: that has already had its literal dots removed, so
# "/latam/%2e/../x" would lose the "%2e" a browser reads as a dot. Only
# then do the surveyed client families apply.
url_encoded_dots_only_v1 <- function(input, whatwg) {
  r <- url_target_parts_v1(target_utf8_bytes_v1(input))
  w <- url_target_parts_v1(target_utf8_bytes_v1(whatwg))
  path <- remove_dot_segments_v1(url_decode_dot_segments_v1(r$path))
  identical(c(path, r$query), c(w$path, w$query)) &&
    identical(url_lead_key_v1(r), url_lead_key_v1(w))
}

# Which components ("path", "query" or "both") hold the raw bytes that
# alone separate the two forms, else NA: the INPUT's path, with its query,
# each byte at or above 0x80 escaped upper case (escape_high_bytes_v1()),
# equals the whatwg path and query under the same lead, as
# url_encoded_dots_only_v1() compares them. The path's dot segments are
# not removed: a literal "." or ".." segment, which both forms remove (RFC
# 3986 section 5.2.4) but Python, Go and Java send unchanged, so they send
# neither form, leaves the comparison unequal and the row neutral. NA as
# well when the input's path or query is not valid UTF-8 or holds a
# combining mark (Unicode category M): Java writes NFC there, which no step
# here models.
url_high_bytes_only_v1 <- function(input, whatwg) {
  r <- url_target_parts_v1(target_utf8_bytes_v1(input))
  path <- r$path
  text <- rawToChar(c(path, r$query))
  if (!validUTF8(text)) {
    return(NA_character_)
  }
  Encoding(text) <- "UTF-8"
  if (grepl("\\p{M}", text, perl = TRUE)) {
    return(NA_character_)
  }
  e <- url_target_parts_v1(escape_high_bytes_v1(c(r$lead, path, r$query)))
  w <- url_target_parts_v1(target_utf8_bytes_v1(whatwg))
  same <- identical(c(e$path, e$query), c(w$path, w$query)) &&
    identical(url_lead_key_v1(r), url_lead_key_v1(w))
  high <- c(path = any(path >= as.raw(0x80)),
            query = any(r$query >= as.raw(0x80)))
  if (!same || !any(high)) {
    return(NA_character_)
  }
  if (all(high)) "both" else names(high)[high]
}

# A target's bytes in UTF-8: a latin1-marked target is converted, any other
# is taken as it is, so a latin1 URL and its UTF-8 twin compare alike.
target_utf8_bytes_v1 <- function(url) {
  charToRaw(if (identical(Encoding(url), "latin1")) enc2utf8(url) else url)
}

# The lead of url_target_parts_v1() with the differences no matcher reads
# apart folded: ASCII lower case, and a default port (80 for http, 443 for
# https) dropped after an authority.
url_lead_key_v1 <- function(target) {
  lead <- ascii_lower_raw_v1(target$lead)
  scheme <- ascii_lower_raw_v1(target$scheme)
  default <- if (!target$has_authority) {
    NULL
  } else if (identical(scheme, charToRaw("http:"))) {
    charToRaw(":80")
  } else if (identical(scheme, charToRaw("https:"))) {
    charToRaw(":443")
  }
  n <- length(lead)
  k <- length(default)
  if (k > 0L && n > k && identical(lead[(n - k + 1L):n], default)) {
    lead <- lead[seq_len(n - k)]
  }
  lead
}

# `disagreement_clients` for flagged rows: each side's decision, and the
# client families when the two forms differ only through encoded dot
# segments (`named`), or only through raw bytes escaped upper case
# (`escaped`: the components, "path", "query" or "both", else NA);
# otherwise a neutral text. `failed` rows have no whatwg decision and are
# never named.
url_disagreement_text_v1 <- function(rfc3986, whatwg, failed, named,
                                     escaped = NA_character_) {
  families <- url_client_families_v1()
  escapes <- url_escape_families_v1()
  shown <- function(x) ifelse(is.na(x), "undecided", x)
  left <- paste("rfc3986", shown(rfc3986))
  failed <- rep_len(failed, length(left))
  named <- rep_len(named, length(left))
  right <- ifelse(
    failed, "whatwg cannot parse the URL", paste("whatwg", shown(whatwg))
  )
  out <- sprintf(
    paste0(
      "%s; %s: the forms differ in more than dot segments; no client ",
      "survey covers this"
    ),
    left, right
  )
  out[failed] <- sprintf(
    "%s; %s; no client survey covers this", left[failed], right[failed]
  )
  out[named] <- sprintf(
    "%s (dot segments as in: %s); %s (dot segments as in: %s)",
    left[named], families[["rfc3986"]], right[named], families[["whatwg"]]
  )
  escaped <- rep_len(escaped, length(left))
  for (part in c("path", "query", "both")) {
    at <- !is.na(escaped) & escaped == part
    parts <- if (part == "both") c("path", "query") else part
    side <- function(s) {
      paste(vapply(parts, function(p) escapes[[p]][[s]], ""), collapse = "; ")
    }
    out[at] <- sprintf(
      "%s (%s); %s (%s)",
      left[at], side("rfc3986"), right[at], side("whatwg")
    )
  }
  out
}

# The decision of `rows` when the matcher reads `target`: the selected pass's
# decision where the matcher already read that target, else a pass of
# `decide(rows, urls)` over the rest.
side_decision_v1 <- function(rows, target, matcher_url, decided, decide) {
  out <- decided[rows]
  again <- !bytes_equal_v1(target[rows], matcher_url[rows])
  if (any(again)) {
    out[again] <- decide(rows[again], target[rows[again]])
  }
  out
}

# The whatwg targets of `rows` (full-length vectors, NA elsewhere) and
# which of them rurl cannot parse: taken from the selected pass under
# "whatwg", computed here for those rows only otherwise, from the readings that
# the selected pass made (`readings`).
url_compared_whatwg_v1 <- function(preprocessed, rows) {
  n <- length(preprocessed$url)
  url <- rep(NA_character_, n)
  failed <- rep(FALSE, n)
  if (is.null(preprocessed$whatwg_url)) {
    if (!is.null(preprocessed$unique_map)) {
      row_ids <- preprocessed$unique_map[rows]
      u_ids <- unique(row_ids)
      computed <- whatwg_matcher_urls_v1(
        preprocessed$unique_url[u_ids],
        url_readings_of_v1(preprocessed$readings, u_ids)
      )
      pos <- match(row_ids, u_ids)
      url[rows] <- computed$url[pos]
      failed[rows] <- computed$failed[pos]
    } else {
      computed <- whatwg_matcher_urls_v1(preprocessed$url[rows])
      url[rows] <- computed$url
      failed[rows] <- computed$failed
    }
  } else {
    url[rows] <- preprocessed$whatwg_url[rows]
    failed[rows] <- preprocessed$whatwg_failed[rows]
  }
  list(url = url, failed = failed)
}

# `preprocessing_disagreement` and `disagreement_clients` for every row.
# Only matcher rows the selected pass decided are compared; every other row
# is FALSE with NA clients. Under "none" every decided row is NA and
# nothing is computed. Under "rfc3986" a decided row over the cap is NA,
# and its whatwg form is never computed. A row whose two forms are known to be
# alike (url_readings_v1()) is FALSE without one. A compared row is TRUE where
# whatwg cannot parse the URL, or where the two targets differ in more
# than url_targets_alike_v1() folds and the matcher decides them
# differently; a second matcher pass runs only on those rows.
# `url_decision` is the selected pass's; `decide(rows, urls)` returns the
# url_decision of `rows` when the matcher reads `urls`.
url_disagreement_v1 <- function(preprocessed, matcher_rows, url_decision,
                                decide) {
  n <- length(preprocessed$url)
  flag <- rep(FALSE, n)
  clients <- rep(NA_character_, n)
  rows <- matcher_rows[!is.na(url_decision[matcher_rows])]
  not_compared <- url_disagreement_uncompared_v1(
    preprocessed$url_normalization
  )
  if (!is.null(not_compared)) {
    flag[rows] <- NA
    clients[rows] <- not_compared
    return(list(flag = flag, clients = clients))
  }
  if (identical(preprocessed$url_normalization, "rfc3986")) {
    over <- rows[
      nchar(preprocessed$url[rows], type = "bytes") >
        url_disagreement_max_bytes_v1()
    ]
    flag[over] <- NA
    clients[over] <- url_disagreement_not_compared_v1()
    rows <- setdiff(rows, over)
  }
  rows <- rows[!preprocessed$alike[rows]]
  if (length(rows) == 0L) {
    return(list(flag = flag, clients = clients))
  }
  whatwg <- url_compared_whatwg_v1(preprocessed, rows)
  side <- function(at, target) {
    side_decision_v1(
      at, target, preprocessed$matcher_url, url_decision, decide
    )
  }
  bad <- rows[whatwg$failed[rows]]
  if (length(bad) > 0L) {
    flag[bad] <- TRUE
    clients[bad] <- url_disagreement_text_v1(
      side(bad, preprocessed$rfc3986_url), NA_character_, TRUE, FALSE
    )
  }
  ok <- rows[!whatwg$failed[rows]]
  cand <- ok[!url_rows_alike_v1(preprocessed, whatwg$url, ok)]
  if (length(cand) == 0L) {
    return(list(flag = flag, clients = clients))
  }
  rfc3986 <- side(cand, preprocessed$rfc3986_url)
  other <- side(cand, whatwg$url)
  apart <- !mapply(identical, rfc3986, other, USE.NAMES = FALSE)
  hit <- cand[apart]
  if (length(hit) > 0L) {
    cause <- url_disagreement_cause_v1(preprocessed, whatwg$url, hit)
    flag[hit] <- TRUE
    clients[hit] <- url_disagreement_text_v1(
      rfc3986[apart], other[apart], FALSE, cause$named, cause$escaped
    )
  }
  list(flag = flag, clients = clients)
}

# Why no row is compared under `url_normalization`; NULL where rows are.
url_disagreement_uncompared_v1 <- function(url_normalization) {
  if (identical(url_normalization, "none")) {
    url_disagreement_not_compared_none_v1()
  } else if (url_normalization %in% agent_preset_ids_v1()) {
    url_disagreement_not_compared_preset_v1(url_normalization)
  } else if (identical(url_normalization, "custom")) {
    url_disagreement_not_available_custom_v1()
  }
}

# The rows to compute on and each given row's place in them (`place`): one row
# for each distinct URL among `rows` where the caller mapped its URLs
# (`unique_map`), else `rows` as they are.
url_distinct_rows_v1 <- function(preprocessed, rows) {
  if (is.null(preprocessed$unique_map) || length(rows) <= 1L) {
    return(list(rows = rows, place = seq_along(rows)))
  }
  ids <- preprocessed$unique_map[rows]
  first <- !duplicated(ids)
  list(rows = rows[first], place = match(ids, ids[first]))
}

# Whether the two targets of each of `rows` are alike.
url_rows_alike_v1 <- function(preprocessed, whatwg_url, rows) {
  distinct <- url_distinct_rows_v1(preprocessed, rows)
  url_targets_alike_v1(
    preprocessed$rfc3986_url[distinct$rows], whatwg_url[distinct$rows]
  )[distinct$place]
}

# What sets the two targets of each of `rows` apart: `named` where encoded dot
# segments alone do, and `escaped`, url_high_bytes_only_v1()'s answer, for the
# others.
url_disagreement_cause_v1 <- function(preprocessed, whatwg_url, rows) {
  distinct <- url_distinct_rows_v1(preprocessed, rows)
  given <- preprocessed$url[distinct$rows]
  whatwg_url <- whatwg_url[distinct$rows]
  named <- as.logical(mapply(
    url_encoded_dots_only_v1, given, whatwg_url, USE.NAMES = FALSE
  ))
  escaped <- rep(NA_character_, length(given))
  escaped[!named] <- as.character(mapply(
    url_high_bytes_only_v1, given[!named], whatwg_url[!named],
    USE.NAMES = FALSE
  ))
  list(named = named[distinct$place], escaped = escaped[distinct$place])
}

# The URL's bytes as written, and the mark a rebuilt string takes. A latin1
# string is worked on in its latin1 bytes and keeps its mark: every byte
# this file looks for is ASCII, and the native bindings convert a latin1
# string to UTF-8 (cpp11) whether or not it was rebuilt.
url_bytes_v1 <- function(url) {
  list(bytes = charToRaw(url), encoding = Encoding(url))
}

# `bytes` from position `from` to the end; raw(0) past the end.
byte_tail_v1 <- function(bytes, from) {
  if (from > length(bytes)) {
    return(raw(0))
  }
  bytes[from:length(bytes)]
}

# The first position holding one of `set`, or NA: one pass over `bytes`.
first_byte_of_v1 <- function(bytes, set) {
  match(TRUE, bytes %in% set)
}

# RFC 3986 Appendix B on raw bytes: `scheme` (with its ":"), whether an
# authority is present and its bytes (without "//"), `path`, `query` (with
# its "?"), and whether a fragment was present. The authority ends at the
# first "/", "?" or "#" (section 3.2).
url_split_rfc3986_v1 <- function(bytes) {
  hash <- match(as.raw(0x23), bytes)
  fragment <- !is.na(hash)
  if (fragment) {
    bytes <- bytes[seq_len(hash - 1L)]
  }
  scheme <- raw(0)
  delim <- first_byte_of_v1(bytes, as.raw(c(0x3a, 0x2f, 0x3f)))
  if (!is.na(delim) && delim > 1L && bytes[[delim]] == as.raw(0x3a)) {
    scheme <- bytes[seq_len(delim)]
    bytes <- byte_tail_v1(bytes, delim + 1L)
  }
  has_authority <- length(bytes) >= 2L &&
    identical(bytes[1:2], charToRaw("//"))
  authority <- raw(0)
  if (has_authority) {
    bytes <- byte_tail_v1(bytes, 3L)
    end <- first_byte_of_v1(bytes, as.raw(c(0x2f, 0x3f)))
    end <- if (is.na(end)) length(bytes) else end - 1L
    authority <- bytes[seq_len(end)]
    bytes <- byte_tail_v1(bytes, end + 1L)
  }
  question <- match(as.raw(0x3f), bytes)
  if (is.na(question)) {
    path <- bytes
    query <- raw(0)
  } else {
    path <- bytes[seq_len(question - 1L)]
    query <- byte_tail_v1(bytes, question)
  }
  list(
    scheme = scheme, has_authority = has_authority, authority = authority,
    path = path, query = query, fragment = fragment
  )
}

# host[:port]: the authority after its last "@" (userinfo cannot hold one).
url_host_port_v1 <- function(authority) {
  at <- which(authority == as.raw(0x40))
  if (length(at) == 0L) {
    return(authority)
  }
  byte_tail_v1(authority, at[[length(at)]] + 1L)
}

# RFC 3986 section 5.2.4 remove_dot_segments, step for step, on raw bytes.
# Only the literal segments "." and ".." are dots; "%2e" is not decoded.
# Each output entry is one segment with its leading "/", so "remove the last
# segment and its preceding /" pops one entry. The output is a preallocated
# stack with a top index, and the slash positions are found in one pass and
# walked forward with the input pointer, so the work is linear in the path
# length: each step moves the pointer forward or ends the loop, and each
# step does a bounded amount of work apart from the segment copy in E, whose
# copies add up to the path length.
remove_dot_segments_v1 <- function(path) {
  n <- length(path)
  if (n == 0L) {
    return(path)
  }
  slash <- as.raw(0x2f)
  slashes <- c(which(path == slash), n + 1L)
  next_slash <- 1L # slashes[next_slash] is the first slash past the pointer
  out <- vector("list", n)
  top <- 0L
  i <- 1L
  while (i <= n) {
    step <- dot_segment_step_v1(path, i)
    if (is.null(step)) {
      # E: move the first segment, with its leading "/", to the output.
      while (slashes[[next_slash]] <= i) {
        next_slash <- next_slash + 1L
      }
      end <- slashes[[next_slash]] - 1L
      top <- top + 1L
      out[[top]] <- path[i:end]
      i <- end + 1L
    } else {
      if (step$pop) {
        top <- max(top - 1L, 0L)
      }
      if (step$push) {
        top <- top + 1L
        out[[top]] <- slash
      }
      i <- i + step$ahead
    }
  }
  if (top == 0L) raw(0) else unlist(out[seq_len(top)], use.names = FALSE)
}

# Steps A to D of section 5.2.4 in its order, one entry per input prefix.
# `whole`: the step applies only where the prefix is all that is left.
# `ahead`: how many bytes the pointer moves. `pop` removes the output's last
# segment, and then `push` puts a "/" out.
dot_segment_steps_v1 <- local({
  step <- function(prefix, whole = FALSE, ahead = nchar(prefix), pop = FALSE,
                   push = FALSE) {
    list(prefix = charToRaw(prefix), whole = whole, ahead = ahead, pop = pop,
         push = push)
  }
  list(
    step("../"), # A
    step("./"), # A
    step("/./", ahead = 2L), # B: "/./" -> "/"
    step("/.", whole = TRUE, push = TRUE), # B: "/." -> "/"
    step("/../", ahead = 3L, pop = TRUE), # C: "/../" -> "/"
    step("/..", whole = TRUE, pop = TRUE, push = TRUE), # C: "/.." -> "/"
    step(".", whole = TRUE), # D
    step("..", whole = TRUE) # D
  )
})

# The step that applies at byte `i` of `path`, NULL where none does and the
# next segment is moved (step E).
dot_segment_step_v1 <- function(path, i) {
  n <- length(path)
  for (step in dot_segment_steps_v1) {
    end <- i + length(step$prefix) - 1L
    if ((if (step$whole) end == n else end <= n) &&
          identical(path[i:end], step$prefix)) {
      return(step)
    }
  }
  NULL
}

# Why `bytes` is not a valid RFC 3986 URI, as the classes found, in a fixed
# order; character(0) when none is. Lexical only: nothing is re-encoded.
rfc3986_invalid_classes_v1 <- function(bytes) {
  code <- as.integer(bytes)
  outside <- c(0x22, 0x3c, 0x3e, 0x5e, 0x60, 0x7b, 0x7c, 0x7d) # "<>^`{|}
  percent <- which(code == 0x25)
  hex <- c(0x30:0x39, 0x41:0x46, 0x61:0x66)
  stray <- vapply(percent, function(p) {
    p + 2L > length(code) || !all(code[p + 1:2] %in% hex)
  }, logical(1L))
  found <- c(
    `raw space` = any(code == 0x20),
    `raw non-ASCII` = any(code >= 0x80),
    backslash = any(code == 0x5c),
    `character outside RFC 3986` = any(code < 0x20 | code == 0x7f) ||
      any(code %in% outside),
    `stray %` = any(stray)
  )
  names(found)[found]
}

# The row note: what is invalid, then the authority, then each change,
# joined by "; "; NA when the input is a valid RFC 3986 URI with an
# authority and preprocessing changed nothing. `no_authority` is "slash"
# (no authority, a "/" in the path), "none" (no authority and no "/") or
# NA (an authority). `dots` is "removed", "kept" (removing them would have
# started the path with "//") or NA (none found).
url_preprocessing_note_v1 <- function(invalid, no_authority, dots, userinfo,
                                      fragment) {
  section <- "\u00a7"
  parts <- c(
    if (length(invalid) > 0L) {
      paste0("not a valid RFC 3986 URI: ", toString(invalid))
    },
    switch(
      no_authority,
      slash = "no authority: path read from the first /",
      none = "no authority and no /: evaluated as given"
    ),
    switch(
      dots,
      removed = if (length(invalid) > 0L) {
        "dot segments removed as given"
      } else {
        paste0("RFC 3986 ", section, "5.2.4 removed dot segments")
      },
      kept = paste0(
        "dot segments left in place: removing them would start the path ",
        "with // (RFC 3986 ", section, "5.2.4)"
      )
    ),
    if (userinfo) paste0("userinfo removed (RFC 3986 ", section, "3.2.1)"),
    if (fragment) paste0("fragment dropped (RFC 3986 ", section, "3.5)")
  )
  if (length(parts) == 0L) NA_character_ else paste(parts, collapse = "; ")
}

# The no-authority reading of `path`: the bytes before its first "/" are
# kept, and the rest is the path the backend reads.
url_path_after_first_slash_v1 <- function(path) {
  slash <- match(as.raw(0x2f), path)
  keep <- if (is.na(slash)) length(path) else slash - 1L
  list(
    lead = path[seq_len(keep)], rest = byte_tail_v1(path, keep + 1L),
    no_authority = if (is.na(slash)) "none" else "slash"
  )
}

# The target a backend reads, split the way "rfc3986" splits it, which
# "whatwg" reuses for a URL with no scheme: `lead` (the scheme, then "//"
# and host[:port] when there is an authority, else the bytes before the
# path's first "/"), `path` (the path the backend reads), `query` (with its
# "?"), whether userinfo or a fragment was dropped, and `no_authority`
# ("slash", "none" or NA, as url_preprocessing_note_v1() takes it).
url_target_parts_v1 <- function(bytes) {
  parts <- url_split_rfc3986_v1(bytes)
  userinfo <- FALSE
  no_authority <- NA_character_
  if (parts$has_authority) {
    host <- url_host_port_v1(parts$authority)
    userinfo <- !identical(host, parts$authority)
    lead <- c(parts$scheme, charToRaw("//"), host)
    path <- parts$path
  } else {
    # No authority (the text entry point accepts "/a/../b" and
    # "example.com/a"): the path the backend reads starts at the first "/".
    split <- url_path_after_first_slash_v1(parts$path)
    lead <- c(parts$scheme, split$lead)
    path <- split$rest
    no_authority <- split$no_authority
  }
  list(
    scheme = parts$scheme, has_authority = parts$has_authority, lead = lead,
    path = path, query = parts$query, userinfo = userinfo,
    fragment = parts$fragment, no_authority = no_authority
  )
}

# Whether `path` starts with "//", which after a lead with no authority
# would read as one.
path_starts_with_slashes_v1 <- function(path) {
  length(path) >= 2L && identical(path[1:2], charToRaw("//"))
}

# `bytes` as a string with the mark `encoding` ("unknown" leaves it
# unmarked).
string_with_mark_v1 <- function(bytes, encoding) {
  out <- rawToChar(bytes)
  if (!identical(encoding, "unknown")) {
    Encoding(out) <- encoding
  }
  out
}

# One URL under "rfc3986": the rebuilt URL and its note.
rfc3986_matcher_url_v1 <- function(url) {
  input <- url_bytes_v1(url)
  target <- url_target_parts_v1(input$bytes)
  path <- remove_dot_segments_v1(target$path)
  dots <- if (identical(path, target$path)) NA_character_ else "removed"
  rebuilt <- c(target$lead, path, target$query)
  fragment <- target$fragment
  if (!target$has_authority && identical(dots, "removed") &&
        path_starts_with_slashes_v1(path)) {
    # Removing the dots would turn the path into an authority that the
    # input does not have ("/a/..//h/x" -> "//h/x"): keep the input.
    dots <- "kept"
    rebuilt <- input$bytes
    fragment <- FALSE
  }
  note <- url_preprocessing_note_v1(
    invalid = rfc3986_invalid_classes_v1(input$bytes),
    no_authority = target$no_authority,
    dots = dots,
    userinfo = target$userinfo,
    fragment = fragment
  )
  # The rebuilt bytes take the input's mark, so an unchanged URL comes back
  # with its bytes and its mark.
  list(url = string_with_mark_v1(rebuilt, input$encoding), note = note)
}

# ---- agent presets (ROBO-uyfryhlz) ------------------------------------------

# One matcher URL and one note per row under a preset mode. NA and empty
# URLs pass as they are, with no note, as in every mode. `written_url` is the
# second URL that a preset checks (agent_checks_written_v1()), with the note of
# a row that it decides; NA where there is none.
#
# URLs of one shape (agent_url_shapes_v1()) get the same note, and the steps
# change them alike. So each shape is read once (#202), and the steps run on a
# URL itself only where they change its shape by more than a "/" at the end.
# A URL over the length limit is read alone: PCRE gives up on some very long
# ones, and few of them share a shape. A shape doesn't keep the names of a
# query's parameters, so the queries are rebuilt first, all at once (#251), and
# a URL shares a note only with those whose query fares as its own does.
agent_matcher_urls_v1 <- function(url, preset) {
  none <- rep(NA_character_, length(url))
  out <- list(url = url, note = none, written_url = none, written_note = none)
  steps <- agent_preset_url_steps_v1(preset)
  given <- !is.na(url) & nzchar(url)
  long <- nchar(url, "bytes") > url_disagreement_max_bytes_v1()
  for (i in which(given & long)) {
    row <- agent_matcher_url_v1(url[[i]], preset, steps)
    for (part in names(row)) {
      out[[part]][[i]] <- row[[part]]
    }
  }
  rows <- which(given & !long)
  if (length(rows) == 0L) {
    return(out)
  }
  shape <- agent_url_shapes_v1(url[rows])
  state <- NULL
  if (agent_rebuilds_query_v1(preset)) {
    steps <- steps[!startsWith(steps, "rebuild_query_")]
    queries <- agent_query_states_v1(url[rows], preset)
    state <- queries$state
  }
  key <- paste(state, shape)
  first <- which(!duplicated(key))
  shapes <- shape[first]
  read <- lapply(first, function(i) {
    agent_matcher_url_v1(shape[[i]], preset, steps, state[i])
  })
  after <- vapply(read, `[[`, "", "url")
  kept <- bytes_equal_v1(after, shapes)
  cut <- bytes_equal_v1(paste0(after, "/"), shapes)
  of <- match(key, key[first])
  out$note[rows] <- vapply(read, `[[`, "", "note")[of]
  at <- rows[cut[of]]
  out$url[at] <- sub("/$", "", url[at], useBytes = TRUE)
  Encoding(out$url) <- Encoding(url)
  for (i in rows[!(kept | cut)[of]]) {
    out$url[[i]] <- url_byte_steps_v1(url[[i]], steps)$url
  }
  # The second URL, where the shape has one.
  out$written_note[rows] <- vapply(read, function(row) {
    if (is.null(row$written_note)) NA_character_ else row$written_note
  }, "")[of]
  written <- agent_written_steps_v1(steps)
  for (i in rows[!is.na(out$written_note[rows])]) {
    out$written_url[[i]] <- url_byte_steps_v1(url[[i]], written)$url
  }
  changed <- which(state == "changed")
  for (part in c("url", "written_url")) {
    at <- changed[!is.na(out[[part]][rows[changed]])]
    if (length(at) > 0L) {
      out[[part]][rows[at]] <- agent_put_query_v1(
        out[[part]][rows[at]], queries$query[at]
      )
    }
  }
  out
}

# Each URL with what no step and no note of an agent reader looks at written
# short: a run of letters and digits as "a", and before the query and the
# fragment also "a.a", "a-a", "a_a" and "a~a" as "a", and "/a/a" as "/a". An
# escape stays as it is, and so does the "/a" of a host, so that a path stays
# one. Marked as bytes: match() takes a latin1 character and the same one in
# UTF-8 for equal, and the notes tell them apart.
agent_url_shapes_v1 <- function(url) {
  Encoding(url) <- "bytes"
  after_path <- "(?s)[?#].*(*SKIP)(*FAIL)|"
  for (step in list(
    c("%[0-9A-Fa-f]{2}(*SKIP)(*FAIL)|[0-9A-Za-z]+", "a"),
    c(paste0(after_path, "a(?:[._~-]++a)++"), "a"),
    c(paste0(after_path, "(?<!/)/a(?=/a)"), "")
  )) {
    url <- gsub(step[[1L]], step[[2L]], url, perl = TRUE, useBytes = TRUE)
  }
  Encoding(url) <- "bytes"
  url
}

# The hex digits of every `%` followed by two hex digits, in upper case,
# byte by byte: no locale reads them. A `%` without two hex digits after it
# (`%zz`, `%3`, a trailing `%`) is left as it is, and nothing is decoded,
# so `%2f` becomes `%2F`, never `/` or `%252F`.
agent_upper_escapes_v1 <- function(bytes) {
  n <- length(bytes)
  if (n < 3L) {
    return(bytes)
  }
  hex <- bytes %in% as.raw(c(0x30:0x39, 0x41:0x46, 0x61:0x66))
  pct <- which(bytes[seq_len(n - 2L)] == as.raw(0x25))
  pct <- pct[hex[pct + 1L] & hex[pct + 2L]]
  digits <- c(pct + 1L, pct + 2L)
  lower <- digits[bytes[digits] %in% as.raw(0x61:0x66)]
  bytes[lower] <- as.raw(as.integer(bytes[lower]) - 32L)
  bytes
}

# The escapes in a path that both Claude-User and ChatGPT-User were seen to
# write as the plain character (#246), as character codes: ! $ & ' ( ) * , : =
# @. ChatGPT-User does the same with `%3B`.
agent_path_escapes_v1 <- function() {
  c(0x21L, 0x24L, 0x26L:0x2AL, 0x2CL, 0x3AL, 0x3DL, 0x40L)
}

# Those of a letter, a digit, `-`, `_` or `~`. Both agents, and Gemini's, wrote
# each kind as the plain character (`%7E %41 %7A %31 %2D %5F`). `%2E` is not
# here: of the first two it was not asked outside a dot segment. Gemini's has
# agent_decode_path_dot_v1().
agent_unreserved_escapes_v1 <- function() {
  c(0x2DL, 0x30L:0x39L, 0x41L:0x5AL, 0x5FL, 0x61L:0x7AL, 0x7EL)
}

# The positions in `bytes` of the path that the backend reads.
agent_path_span_v1 <- function(bytes) {
  hash <- match(as.raw(0x23), bytes)
  end <- if (is.na(hash)) length(bytes) else hash - 1L
  target <- url_target_parts_v1(bytes[seq_len(end)])
  end <- end - length(target$query)
  end - length(target$path) + seq_along(target$path)
}

# Those of the query, its `?` included.
agent_query_span_v1 <- function(bytes) {
  hash <- match(as.raw(0x23), bytes)
  end <- if (is.na(hash)) length(bytes) else hash - 1L
  size <- length(url_target_parts_v1(bytes[seq_len(end)])$query)
  end - size + seq_len(size)
}

# `bytes` with each escape in the path, or in what `span` gives, whose character
# code is in `codes`, in either case, written as its character. One pass, so
# nothing it writes is read again. The URL is taken apart only where it holds
# such an escape.
agent_decode_path_v1 <- function(bytes, codes, span = agent_path_span_v1) {
  at <- which(utils::head(bytes, -2L) == as.raw(0x25))
  if (length(at) == 0L) {
    return(bytes)
  }
  digits <- as.raw(c(0x30:0x39, 0x41:0x46, 0x61:0x66))
  value <- c(0:15, 10:15)
  code <- 16L * value[match(bytes[at + 1L], digits)] +
    value[match(bytes[at + 2L], digits)]
  held <- which(code %in% codes)
  if (length(held) > 0L) {
    held <- held[at[held] %in% span(bytes)]
  }
  if (length(held) == 0L) {
    return(bytes)
  }
  at <- at[held]
  bytes[at] <- as.raw(code[held])
  bytes[-c(at + 1L, at + 2L)]
}

agent_decode_path_escapes_v1 <- function(bytes) {
  agent_decode_path_v1(bytes, agent_path_escapes_v1())
}

agent_decode_path_semicolon_v1 <- function(bytes) {
  agent_decode_path_v1(bytes, 0x3BL)
}

agent_decode_path_unreserved_v1 <- function(bytes) {
  agent_decode_path_v1(bytes, agent_unreserved_escapes_v1())
}

# The same in the query, a dot included, which Gemini's check was seen to read
# so for a digit (#273).
agent_decode_query_unreserved_v1 <- function(bytes) {
  agent_decode_path_v1(
    bytes, c(agent_unreserved_escapes_v1(), 0x2EL), agent_query_span_v1
  )
}

# An escaped dot in the path as a dot, as Gemini was seen to read it (#273). A
# dot segment (`%2e`, `.%2E`, ...) was not asked and stays as it is.
agent_decode_path_dot_v1 <- function(bytes) {
  agent_decode_path_v1(bytes, 0x2EL, agent_plain_segment_span_v1)
}

# The positions of agent_path_span_v1() but those of its dot segments.
agent_plain_segment_span_v1 <- function(bytes) {
  span <- agent_path_span_v1(bytes)
  at <- gregexpr(
    "(?:^|(?<=/))(?:[.]|%2[eE]){1,2}(?=/|\\z)", rawToChar(bytes[span]),
    perl = TRUE, useBytes = TRUE
  )[[1L]]
  if (at[[1L]] < 0L) {
    return(span)
  }
  span[-unlist(Map(seq, at, length.out = attr(at, "match.length")))]
}

# Each `+` in the path as `%2B`, as ChatGPT-User asks for it (#246).
agent_encode_path_plus_v1 <- function(bytes) {
  at <- which(bytes == as.raw(0x2B))
  if (length(at) == 0L) {
    return(bytes)
  }
  at <- at[at %in% agent_path_span_v1(bytes)]
  out <- as.list(bytes)
  out[at] <- list(charToRaw("%2B"))
  as.raw(unlist(out))
}

# Whether a preset also checks the URL with the escapes in its path as written,
# and refuses it if either form is blocked: Claude-User, seen for `%24`, `%2A`,
# `%2C` and `%3A` (#246).
agent_checks_written_v1 <- function(preset) {
  identical(preset, "claude")
}

# The steps of that second form: all of `steps` but those that write the path's
# escapes plain.
agent_written_steps_v1 <- function(steps) {
  setdiff(steps, c("decode_path_escapes", "decode_path_unreserved"))
}

# Each `/` in the query (after the first `?`, before any `#`) as `%2F`. The
# fragment is left as given.
agent_encode_query_slash_v1 <- function(bytes) {
  hash <- match(as.raw(0x23), bytes)
  end <- if (is.na(hash)) length(bytes) else hash - 1L
  question <- match(as.raw(0x3f), bytes[seq_len(end)])
  if (is.na(question) || question >= end) {
    return(bytes)
  }
  query <- bytes[(question + 1L):end]
  encoded <- unlist(lapply(query, function(b) {
    if (b == as.raw(0x2f)) charToRaw("%2F") else b
  }))
  c(bytes[seq_len(question)], encoded, byte_tail_v1(bytes, end + 1L))
}

# What each agent reader writes for a part of a parameter's name or value when
# it rebuilds a query (#251): the part as given, a character or an escape in
# upper case, and what becomes of it. Only what was seen in a name or a value is
# here (design/reserved-escapes.md). A `%` without two hex digits is `%25`
# (agent_query_write_v1()), and what agent_query_kept_v1() matches stays.
agent_query_values_v1 <- function(preset) {
  unreserved <- c(0x2DL, 0x2EL, 0x30L:0x39L, 0x41L:0x5AL, 0x5FL, 0x61L:0x7AL,
                  0x7EL)
  plain <- strsplit(rawToChar(as.raw(unreserved)), "", fixed = TRUE)[[1L]]
  names(plain) <- sprintf("%%%02X", unreserved)
  kept <- c("+", "%2B", "%3B", "%26", "%3D", "%23", "%25", "%5C", "%5E", "%60",
            "%7B", "%7C", "%7D")
  names(kept) <- kept
  both <- c(plain, kept, "%20" = "+", "=" = "%3D")
  escapes <- function(text) {
    characters <- strsplit(text, "", fixed = TRUE)[[1L]]
    names(characters) <- sprintf("%%%02X", utf8ToInt(text))
    characters
  }
  if (identical(preset, "claude")) {
    escaped <- escapes(":,$*/!()?@[]")
    escape <- names(escaped)
    return(c(both, stats::setNames(escape, escaped),
             stats::setNames(escape, escape)))
  }
  shown <- escapes(":,$*/?@")
  c(both, ";" = "%3B", stats::setNames(shown, shown), shown)
}

# A pattern for one part of a name or a value that both agents keep: a letter, a
# digit, `-`, `.`, `_`, `~`, or the escapes of one character outside ASCII in
# valid UTF-8 (seen for U+00E9).
agent_query_kept_v1 <- function() {
  more <- "%[89AB][0-9A-F]"
  paste(c(
    "[A-Za-z0-9._~-]",
    paste0("%(?:C[2-9A-F]|D[0-9A-F])", more),
    paste0("%(?:E0%[AB]|ED%[89])[0-9A-F]", more),
    paste0("%E[1-9A-CEF]", more, more),
    paste0("%(?:F0%[9AB]|F4%8)[0-9A-F]", more, more),
    paste0("%F[1-3]", more, more, more)
  ), collapse = "|")
}

# A `%` without two hex digits after it.
agent_query_stray_v1 <- function() {
  "%(?![0-9A-Fa-f]{2})"
}

# For each agent that rebuilds queries: where it splits one (`split`), what it
# writes for a part of a name or a value (`values`), and a pattern for a whole
# query that has a parameter and holds nothing but what was asked (`known`).
agent_query_rules_v1 <- lapply(
  c(claude = "claude", chatgpt = "chatgpt"),
  function(preset) {
    split <- if (identical(preset, "claude")) "[&;]" else "&"
    values <- agent_query_values_v1(preset)
    part <- c(agent_query_kept_v1(), agent_query_stray_v1(),
              paste0("\\Q", names(values), "\\E"), split)
    list(
      split = split, values = values,
      known = paste0("\\A(?!", split, "*+\\z)(?:",
                     paste(part, collapse = "|"), ")*+\\z")
    )
  }
)

# The longest query, in bytes, that is rebuilt, as the earlier steps of the
# reader leave it (agent_query_stepped_v1()): so it counts as the same length
# before them and after. One of 1,449 bytes got no usable answer.
agent_query_max_bytes_v1 <- function() {
  1024L
}

# Each of `query` (the text after the `?`, without a fragment) as the agent of
# `preset` writes it anew from its parameters (#251), with its `?`, or "" where
# no parameter is left. NA where it holds something that was not asked: the
# result would be a guess.
#   Claude-User    splits at `&` and `;`, drops a parameter without a name or a
#                  value, then keeps the first of a repeated name, and sorts by
#                  name.
#   ChatGPT-User   splits at `&`, gives a bare name a `=`, and sorts by name
#                  and value.
# Both drop an empty piece (`&&`), and sort by the character codes of what a
# name or a value stands for.
agent_rebuilt_queries_v1 <- function(query, preset) {
  claude <- identical(preset, "claude")
  rules <- agent_query_rules_v1[[preset]]
  out <- rep(NA_character_, length(query))
  # A long one first: PCRE gives up on some of them.
  known <- which(nchar(agent_query_stepped_v1(query, preset), "bytes") <=
                   agent_query_max_bytes_v1())
  given <- agent_query_upper_v1(query[known])
  asked <- grepl(rules$known, given, perl = TRUE, useBytes = TRUE)
  known <- known[asked]
  if (length(known) == 0L) {
    return(out)
  }
  # ASCII alone from here on.
  given <- given[asked]
  Encoding(given) <- "unknown"
  parts <- strsplit(given, rules$split)
  from <- rep(seq_along(parts), lengths(parts))
  parts <- unlist(parts)
  piece <- nzchar(parts)
  from <- from[piece]
  parts <- parts[piece]
  name <- sub("=.*", "", parts)
  value <- agent_query_write_v1(substring(parts, nchar(name) + 2L),
                                rules$values)
  name <- agent_query_write_v1(name, rules$values)
  if (claude) {
    left <- which(nzchar(name) & nzchar(value))
    left <- left[!duplicated(paste(from, name)[left])]
    from <- from[left]
    name <- name[left]
    value <- value[left]
  }
  parts <- paste0(name, rep("=", length(name)), value)
  order <- order(from, agent_query_sorted_v1(name),
                 agent_query_sorted_v1(value), method = "radix")
  rebuilt <- rep("", length(known))
  joined <- vapply(split(parts[order], from[order]), paste, "", collapse = "&")
  rebuilt[as.integer(names(joined))] <- paste0("?", joined)
  if (!claude) {
    # Whether ChatGPT-User sorts by what it writes or by what that stands for
    # was not asked.
    written <- order(from, name, value, method = "radix")
    rebuilt[from[order][parts[order] != parts[written]]] <- NA_character_
  }
  out[known] <- rebuilt
  out
}

# Each of `text`, as agent_query_write_v1() leaves it, in a form that sorts by
# its bytes once the escapes are read: a byte outside ASCII as 0x7F, which is
# above every other character here, and its hex digits.
agent_query_sorted_v1 <- function(text) {
  text <- gsub("+", " ", text, fixed = TRUE)
  text <- gsub("%([89A-F][0-9A-F])", "\x7f\\1", text)
  escapes <- unique(unlist(regmatches(text, gregexpr("%[2-7][0-9A-F]", text))))
  # `%25` last, so that the `%` it stands for begins no other escape.
  for (escape in c(setdiff(escapes, "%25"), "%25")) {
    character <- rawToChar(as.raw(strtoi(substring(escape, 2L), 16L)))
    text <- gsub(escape, character, text, fixed = TRUE)
  }
  text
}

# Each of `value` with its parts written as `values` says
# (agent_query_values_v1()). No part is written as one that is written in
# another way, so the order doesn't matter.
agent_query_write_v1 <- function(value, values) {
  values <- values[names(values) != values]
  value <- gsub(agent_query_stray_v1(), "%25", value, perl = TRUE)
  if (!any(grepl("%", value, fixed = TRUE))) {
    values <- values[!startsWith(names(values), "%")]
  }
  for (part in names(values)) {
    value <- gsub(part, values[[part]], value, fixed = TRUE)
  }
  value
}

# The hex digits of each escape in upper case, as agent_upper_escapes_v1()
# writes them, for many strings at once.
agent_query_upper_v1 <- function(query) {
  gsub("(%[0-9A-Fa-f]{2})", "\\U\\1", query, perl = TRUE, useBytes = TRUE)
}

# Each of `query` as the reader's earlier steps leave it: its escapes in upper
# case, and for Claude-User each `/` as `%2F`.
agent_query_stepped_v1 <- function(query, preset) {
  query <- agent_query_upper_v1(query)
  if (identical(preset, "claude")) {
    query <- gsub("/", "%2F", query, fixed = TRUE, useBytes = TRUE)
  }
  query
}

# Each URL cut at its query: `before` the first `?`, the `query` after it, NA
# where there is none, and `after`, from the `#` on. As bytes.
agent_query_parts_v1 <- function(url) {
  Encoding(url) <- "bytes"
  size <- nchar(url, "bytes")
  at <- regexpr("[?#]", url, useBytes = TRUE)
  at[at < 0L] <- size[at < 0L] + 1L
  has <- substr(url, at, at) == "?"
  rest <- substr(url, at + has, size)
  hash <- regexpr("#", rest, fixed = TRUE, useBytes = TRUE)
  end <- ifelse(hash < 0L, nchar(rest, "bytes"), hash - 1L)
  list(
    before = substr(url, 1L, at - 1L),
    query = ifelse(has, substr(rest, 1L, end), NA_character_),
    after = substr(rest, end + 1L, nchar(rest, "bytes"))
  )
}

# What an agent that rebuilds queries does with the one of each URL (#251):
# `query`, the rebuilt one (agent_rebuilt_queries_v1()), and `state`:
#   "same"     there is no query, or it comes out as the earlier steps of the
#              reader leave it
#   "changed"  it comes out in another way
#   "open"     how it comes out is not known, so it is left
# A query is read only where a path begins before it.
agent_query_states_v1 <- function(url, preset) {
  parts <- agent_query_parts_v1(url)
  state <- rep("same", length(url))
  rebuilt <- rep(NA_character_, length(url))
  has <- which(!is.na(parts$query))
  if (length(has) == 0L) {
    return(list(state = state, query = rebuilt))
  }
  query <- unique(parts$query[has])
  place <- match(parts$query[has], query)
  rebuilt[has] <- agent_rebuilt_queries_v1(query, preset)[place]
  rebuilt[has[!grepl("/", parts$before[has], fixed = TRUE)]] <- NA_character_
  stepped <- agent_query_stepped_v1(query, preset)
  state[has] <- ifelse(rebuilt[has] == paste0("?", stepped)[place], "same",
                       "changed")
  state[has][is.na(rebuilt[has])] <- "open"
  list(state = state, query = rebuilt)
}

# Whether a preset's agent rebuilds the query of a URL (#251).
agent_rebuilds_query_v1 <- function(preset) {
  preset %in% c("claude", "chatgpt")
}

# Each URL with `query` in place of its own.
agent_put_query_v1 <- function(url, query) {
  parts <- agent_query_parts_v1(url)
  out <- paste0(parts$before, query, parts$after)
  Encoding(out) <- Encoding(url)
  out
}

# What a note says of a query that was left because its rebuilt form is not
# known, or is known for too few of its kind to be modeled (`%FF`).
agent_query_open_v1 <- function(preset) {
  sprintf(paste("query left as given for %s: a part of it was not measured or",
                "is not modeled (the answer is approximate)"), preset)
}

# Whether `path` (the path the backend reads) is longer than "/" and ends
# in "/".
agent_nonroot_trailing_slash_v1 <- function(path) {
  length(path) > 1L && path[[length(path)]] == as.raw(0x2f)
}

# One trailing `/` stripped from a non-root path, only when the URL has no
# query and no fragment, so the path's last byte is the URL's. A trailing
# `/` before a query or fragment was not measured and is kept.
agent_strip_trailing_slash_v1 <- function(bytes) {
  target <- url_target_parts_v1(bytes)
  if (length(target$query) > 0L || target$fragment ||
        !agent_nonroot_trailing_slash_v1(target$path)) {
    return(bytes)
  }
  bytes[-length(bytes)]
}

# Whether a `%` in `bytes` is not followed by two hex digits.
agent_stray_percent_v1 <- function(bytes) {
  pct <- which(bytes == as.raw(0x25))
  if (length(pct) == 0L) {
    return(FALSE)
  }
  hex <- c(
    bytes %in% as.raw(c(0x30:0x39, 0x41:0x46, 0x61:0x66)), FALSE, FALSE
  )
  !all(hex[pct + 1L] & hex[pct + 2L])
}

# Whether a path segment is `.` or `..` once `%2e`/`%2E` is read as `.`,
# though not written so (`%2e`, `.%2e`, `%2E%2E`, ...).
agent_encoded_dot_segment_v1 <- function(segments) {
  decoded <- gsub("%2[eE]", ".", segments, useBytes = TRUE)
  any(decoded %in% c(".", "..") & decoded != segments)
}

# The inputs a preset leaves as given because no probe measured how its
# surface reads them, named for the note. The measured but unmodeled
# byte and dot classes are separated in agent_matcher_url_v1().
# It names the classes below; agent_preset_behaviors_v1() records their
# evidence and limits. A byte class not listed gets no note.
agent_unmeasured_v1 <- function(bytes, preset) {
  target <- url_target_parts_v1(bytes)
  path <- target$path
  hash <- match(as.raw(0x23), bytes)
  fragment <- if (is.na(hash)) raw(0) else byte_tail_v1(bytes, hash + 1L)
  # Path, query and fragment: a bracketed IPv6 host is not counted.
  after_host <- c(path, target$query, fragment)
  segments <- strsplit(
    rawToChar(path), "/", fixed = TRUE, useBytes = TRUE
  )[[1L]]
  slashes <- path == as.raw(0x2f)
  trailing <- agent_nonroot_trailing_slash_v1(path)
  code <- as.integer(bytes)
  found <- c(
    "raw byte outside ASCII" = any(code >= 0x80L),
    "raw space" = any(bytes == as.raw(0x20)),
    "control byte" = any(code < 0x20L | code == 0x7fL),
    backslash = any(bytes == as.raw(0x5c)),
    "character RFC 3986 excludes (\"<>^`{|})" =
      any(bytes %in% charToRaw("\"<>^`{|}")),
    "[ or ] outside the host" = any(after_host %in% charToRaw("[]")),
    "a second #" = any(fragment == as.raw(0x23)),
    "% without two hex digits" = agent_stray_percent_v1(bytes),
    "encoded / (%2F) in the path" =
      grepl("%2[fF]", rawToChar(path), useBytes = TRUE),
    "dot segment" = any(segments %in% c(".", "..")),
    "percent-encoded dot segment" = agent_encoded_dot_segment_v1(segments),
    "empty path segment (//)" = length(path) > 1L &&
      any(slashes[-1L] & slashes[-length(path)]),
    userinfo = target$userinfo
  )
  if (identical(preset, "claude")) {
    found[["trailing / before a query or fragment"]] <- trailing &&
      (length(target$query) > 0L || target$fragment)
  } else if (identical(preset, "gemini")) {
    # No rule was asked about either (design/reserved-escapes.md).
    found[["trailing / on a non-root path"]] <- trailing
    found[["/ in the query"]] <- any(target$query == as.raw(0x2f))
  } else {
    # ChatGPT-User's query `/` is observed kept (converters/openai.md,
    # AGEN-nweunrii), so it is not named here.
    found[["trailing / on a non-root path"]] <- trailing
  }
  # Gemini's reader decodes this one (agent_inferred_v1()).
  found[["escaped . outside a dot segment"]] <- preset != "gemini" && any(
    grepl("%2E", segments, ignore.case = TRUE, useBytes = TRUE) &
      !grepl("^([.]|%2E){1,2}$", segments, ignore.case = TRUE,
             useBytes = TRUE)
  )
  names(found)[found]
}

# The raw Unicode target cells covered only three code points in the path.
# Other characters, invalid UTF-8, and raw Unicode outside the path remain
# unmeasured, even when the same URL also holds a measured character.
agent_measured_raw_path_v1 <- function(bytes) {
  if (!utf8_body_valid_v1(bytes)) {
    return(FALSE)
  }
  path <- url_target_parts_v1(bytes)$path
  if (sum(as.integer(bytes) >= 0x80L) !=
        sum(as.integer(path) >= 0x80L)) {
    return(FALSE)
  }
  text <- rawToChar(path)
  Encoding(text) <- "UTF-8"
  points <- utf8ToInt(text)
  high <- points[points > 0x7fL]
  length(high) > 0L && all(high %in% c(0xe9L, 0xa0L, 0x301L))
}

# One URL under a preset: the URL with `steps` applied, in the catalog's
# order, and the note naming each step that changed it, then the unmeasured
# inputs it holds. A preset that also checks the escapes in the path as written
# (agent_checks_written_v1()) has `written_url` where the two differ: the URL
# with every other step applied, and `written_note`, the note of a row that this
# form decides.
# `query`: what becomes of the query (agent_query_states_v1()), from a caller
# that puts the rebuilt one in itself and leaves that step out of `steps`.
agent_matcher_url_v1 <- function(url, preset, steps, query = NULL) {
  stepped <- url_byte_steps_v1(url, steps)
  rebuilt <- if (identical(query, "changed")) agent_query_label_v1(preset)
  if (is.null(query)) {
    query <- if (agent_rebuilds_query_v1(preset)) {
      agent_query_states_v1(url, preset)$state
    }
  }
  # A query that is rebuilt is not left as given, so no note names its parts.
  given <- url
  if (!is.null(query) && query != "open" &&
        !is.na(agent_query_parts_v1(url)$query)) {
    given <- agent_put_query_v1(url, "?a")
  }
  left <- agent_left_as_given_v1(
    url_bytes_v1(given), preset, identical(query, "open")
  )
  inferred <- agent_inferred_v1(url_bytes_v1(url)$bytes, preset)
  note <- function(changed, ...) {
    parts <- c(changed, rebuilt, ..., inferred, left)
    if (length(parts) == 0L) NA_character_ else paste(parts, collapse = "; ")
  }
  # Only an escape can make the two differ.
  written <- if (agent_checks_written_v1(preset) &&
                   grepl("%", url, fixed = TRUE, useBytes = TRUE)) {
    url_byte_steps_v1(url, agent_written_steps_v1(steps))
  }
  if (is.null(written) || identical(written$url, stepped$url)) {
    return(list(url = stepped$url, note = note(stepped$changed)))
  }
  list(
    url = stepped$url,
    note = note(stepped$changed, sprintf(
      "%s also checks the URL with these escapes as written", preset
    )),
    written_url = written$url,
    written_note = note(written$changed, sprintf(paste(
      "%s checks the escapes in the path both as written and as plain",
      "characters: only this form, as written, is blocked"
    ), preset))
  )
}

# What a note says of a URL with an escape in the path or the query that
# Gemini's reader puts in upper case though its check was asked about `%2c`
# alone, or reads as a dot though it was asked about `%2e` in a path alone
# (#273). One that is decoded, such as `%6f`, is none of the first.
agent_inferred_v1 <- function(bytes, preset) {
  if (!identical(preset, "gemini")) {
    return(NULL)
  }
  target <- url_target_parts_v1(bytes)
  path <- target$path
  # The path without the escaped dots that are read as one.
  rest <- url_target_parts_v1(agent_decode_path_dot_v1(bytes))$path
  count <- function(pattern, x) {
    at <- gregexpr(pattern, rawToChar(x), perl = TRUE, useBytes = TRUE)[[1L]]
    sum(at > 0L)
  }
  c(
    if (count(
      "%(?!2[cde]|[46][a-f]|5[af]|7[ae])(?:[a-f][0-9A-Fa-f]|[0-9A-F][a-f])",
      c(path, target$query)
    ) > 0L || count("%2e", rest) > 0L) {
      paste("for gemini only %2c was measured: upper case of other escapes",
            "is inferred")
    },
    if (count("%2[eE]", target$query) > 0L ||
          count("%2E", path) > count("%2E", rest)) {
      paste("for gemini an escaped . was measured only as %2e in a path: %2E,",
            "or one in a query, read as . is inferred")
    }
  )
}

# The clauses of a note on the inputs of a URL (`input`, url_bytes_v1()) that a
# preset leaves as given: those measured but not modeled, then those unmeasured.
# `query_open`: whether the query is one of them (agent_query_states_v1()).
agent_left_as_given_v1 <- function(input, preset, query_open) {
  unmeasured <- agent_unmeasured_v1(input$bytes, preset)
  known <- if (preset %in% c("claude", "chatgpt")) {
    intersect(unmeasured, c("raw byte outside ASCII", "raw space",
                           "dot segment", "percent-encoded dot segment"))
  } else character()
  if ("raw byte outside ASCII" %in% known &&
        !agent_measured_raw_path_v1(input$bytes)) {
    known <- setdiff(known, "raw byte outside ASCII")
  }
  # Only .. and %2E%2E were probed; a mixed or single encoded dot
  # remains unmeasured even when the URL also holds a measured spelling.
  segments <- strsplit(rawToChar(url_target_parts_v1(input$bytes)$path),
                       "/", fixed = TRUE, useBytes = TRUE)[[1L]]
  encoded <- grepl("%2[eE]", segments, useBytes = TRUE) &
    gsub("%2[eE]", ".", segments, useBytes = TRUE) %in% c(".", "..")
  if (any(encoded) &&
        !all(grepl("^%2[eE]%2[eE]$", segments[encoded], useBytes = TRUE))) {
    known <- setdiff(known, "percent-encoded dot segment")
  }
  if ("." %in% segments) {
    known <- setdiff(known, "dot segment")
  }
  unmeasured <- setdiff(unmeasured, known)
  c(
    if (length(known) > 0L) {
      sprintf("left as given, measured but not modeled for %s: %s",
              preset, toString(known))
    },
    if (length(unmeasured) > 0L) {
      sprintf(
        "left as given, unmeasured for %s: %s", preset, toString(unmeasured)
      )
    },
    if (query_open) agent_query_open_v1(preset)
  )
}

# ---- the step catalog (ROBO-kcyfplaz; ADR 0003 sections 3 and 5) -----------

# Each byte at or above 0x80 in the path and query as upper-case `%HH`, the
# way google/robotstxt's MaybeEscapePattern escapes a rule. Nothing else
# changes: a raw space and every other byte below 0x80, an existing escape
# and its case (`%2F`, `%2f`, `%7E`) stay as given, and the scheme, the
# authority (an IDN host stays raw), the bytes before the first "/" of a URL
# with no authority (url_target_parts_v1()) and the fragment are never
# touched. The span follows RFC 3986: the authority ends at the first "/" or
# "?", so a raw byte after a ";" inside it (where Google's GetPathParamsQuery
# would start the path) stays raw, path and query only. One pass over the
# bytes.
escape_high_bytes_v1 <- function(bytes) {
  hash <- match(as.raw(0x23), bytes)
  end <- if (is.na(hash)) length(bytes) else hash - 1L
  target <- url_target_parts_v1(bytes[seq_len(end)])
  span <- length(target$path) + length(target$query)
  if (span == 0L) {
    return(bytes)
  }
  from <- end - span + 1L
  code <- as.integer(bytes[from:end])
  high <- code >= 0x80L
  width <- ifelse(high, 3L, 1L)
  at <- cumsum(width) - width + 1L
  out <- raw(sum(width))
  out[at] <- bytes[from:end]
  hex <- charToRaw("0123456789ABCDEF")
  out[at[high]] <- as.raw(0x25)
  out[at[high] + 1L] <- hex[code[high] %/% 16L + 1L]
  out[at[high] + 2L] <- hex[code[high] %% 16L + 1L]
  c(bytes[seq_len(from - 1L)], out, byte_tail_v1(bytes, end + 1L))
}

# The one catalog of URL steps, in the order they always run, whatever
# order a caller gives (ADR 0003 section 3, "Order"). The two reading steps
# rebuild the URL and write their own note: `whatwg_serialize` is the
# "whatwg" reading and `remove_dot_segments` the "rfc3986" one
# (`url_normalization` is sugar for them). The byte steps change bytes
# only, and the note names each by `label` when it changed the URL.
# `collapse_slashes` (ADR 0003) is not built: no reader uses it and it is
# unmeasured.
url_steps_catalog_v1 <- function() {
  list(
    whatwg_serialize = list(apply = NULL, label = NA_character_),
    remove_dot_segments = list(apply = NULL, label = NA_character_),
    escape_high_bytes = list(
      apply = escape_high_bytes_v1,
      label = "raw bytes at or above 0x80 escaped as upper-case %HH"
    ),
    uppercase_escapes = list(
      apply = agent_upper_escapes_v1,
      label = "percent-escape hex digits uppercased"
    ),
    decode_path_escapes = list(
      apply = agent_decode_path_escapes_v1,
      label = "escaped ! $ & ' ( ) * , : = @ in the path written plain"
    ),
    decode_path_semicolon = list(
      apply = agent_decode_path_semicolon_v1,
      label = "escaped ; in the path written plain"
    ),
    decode_path_dot = list(
      apply = agent_decode_path_dot_v1,
      label = "escaped . in the path written plain"
    ),
    # After the other three: a digit that it writes can complete an escape
    # (`%%33B`), which must not be read again.
    decode_path_unreserved = list(
      apply = agent_decode_path_unreserved_v1,
      label = "escaped letter, digit, -, _ or ~ in the path written plain"
    ),
    decode_query_unreserved = list(
      apply = agent_decode_query_unreserved_v1,
      label = "escaped letter, digit, -, ., _ or ~ in the query written plain"
    ),
    encode_path_plus = list(
      apply = agent_encode_path_plus_v1, label = "+ in the path encoded as %2B"
    ),
    strip_trailing_slash = list(
      apply = agent_strip_trailing_slash_v1, label = "trailing / removed"
    ),
    encode_query_slash = list(
      apply = agent_encode_query_slash_v1,
      label = "/ in the query encoded as %2F"
    ),
    # Last, as agent_matcher_urls_v1() runs them on their own. `rebuilds`: whose
    # rules, in place of `apply` (agent_query_states_v1()).
    rebuild_query_claude = list(
      rebuilds = "claude", label = agent_query_label_v1("claude")
    ),
    rebuild_query_chatgpt = list(
      rebuilds = "chatgpt", label = agent_query_label_v1("chatgpt")
    )
  )
}

# The label of the step that rebuilds a query as the agent of `preset` does.
agent_query_label_v1 <- function(preset) {
  sprintf("query rebuilt from its parameters as %s does", c(
    claude = "Claude-User", chatgpt = "ChatGPT-User"
  )[[preset]])
}

# The step names the facades accept in `url_steps`, in catalog order.
engine_url_steps_v1 <- function() {
  names(url_steps_catalog_v1())
}

# `url_steps`: NULL (the reader's default), or a character vector of
# catalog names, `character()` meaning the URL as given. Returned in catalog
# order with duplicates dropped, so the caller's order never matters.
validate_url_steps_v1 <- function(url_steps) {
  if (is.null(url_steps)) {
    return(NULL)
  }
  steps <- engine_url_steps_v1()
  if (!is.character(url_steps) || !all(url_steps %in% steps)) {
    robots_abort(
      sprintf(
        "`url_steps` must be NULL or a character vector of %s.",
        paste0("\"", steps, "\"", collapse = ", ")
      ),
      "robotstxtr_invalid_url_steps"
    )
  }
  steps[steps %in% url_steps]
}

# `url_steps` replaces the list `url_normalization` selects, so the two are
# never given together, on any reader.
url_steps_conflict_v1 <- function(url_steps, normalization_given) {
  if (!is.null(url_steps) && normalization_given) {
    robots_abort(
      "`url_steps` replaces `url_normalization`; give only one of them.",
      "robotstxtr_reader_conflict"
    )
  }
}

# The step list a mode stands for: an agent reader's own list, or the
# `url_normalization` sugar (ADR 0003 section 5).
url_steps_default_v1 <- function(url_normalization) {
  if (url_normalization %in% agent_preset_ids_v1()) {
    return(agent_preset_url_steps_v1(url_normalization))
  }
  switch(
    url_normalization,
    rfc3986 = "remove_dot_segments",
    whatwg = "whatwg_serialize",
    none = character()
  )
}

# The mode a recipe equals, when it is the "rfc3986" or "whatwg" reading
# alone (the only recipes the disagreement flag is computed for); NULL
# otherwise.
url_steps_reading_v1 <- function(steps) {
  if (identical(steps, "remove_dot_segments")) {
    "rfc3986"
  } else if (identical(steps, "whatwg_serialize")) {
    "whatwg"
  }
}

# The notice a row read through a recipe other than its reader's default
# carries, in place of that reader's evidence note: no measured surface
# stands behind the recipe.
url_steps_notice_v1 <- function(steps) {
  sprintf(
    "custom url_steps recipe, not a measured reader surface: %s",
    if (length(steps) == 0L) "none, the URL as given" else toString(steps)
  )
}

# `notice` after each non-empty row's note.
url_note_with_notice_v1 <- function(note, url, notice) {
  rows <- which(!is.na(url) & nzchar(url))
  note[rows] <- ifelse(
    is.na(note[rows]), notice, paste(note[rows], notice, sep = "; ")
  )
  note
}

# The byte steps of `steps` on one URL, in catalog order: the URL and the
# label of each step that changed it. Only `escape_high_bytes` reads a byte
# at or above 0x80, so before it a latin1-marked URL is converted to UTF-8,
# the bytes the matcher reads it as (the native bindings convert it so), and
# a latin1 URL is escaped as its UTF-8 twin is. Every other step keeps the
# latin1 bytes and mark (url_bytes_v1()). `left`: a clause for each step that
# left the query because its rebuilt form is not known.
url_byte_steps_v1 <- function(url, steps) {
  input <- url_bytes_v1(url)
  bytes <- input$bytes
  encoding <- input$encoding
  catalog <- url_steps_catalog_v1()
  changed <- character()
  left <- character()
  for (step in intersect(names(catalog), steps)) {
    entry <- catalog[[step]]
    if (!is.null(entry$rebuilds)) {
      given <- rawToChar(bytes)
      read <- agent_query_states_v1(given, entry$rebuilds)
      if (read$state == "open") {
        left <- c(left, agent_query_open_v1(entry$rebuilds))
      } else if (!is.na(read$query)) {
        # Compared with the query as it is here: a caller can leave out the
        # earlier steps of the agent's own reader.
        after <- charToRaw(agent_put_query_v1(given, read$query))
        if (!identical(after, bytes)) {
          changed <- c(changed, entry$label)
          bytes <- after
        }
      }
      next
    }
    if (is.null(entry$apply)) {
      next
    }
    if (identical(step, "escape_high_bytes") &&
          identical(encoding, "latin1")) {
      bytes <- charToRaw(enc2utf8(string_with_mark_v1(bytes, "latin1")))
      encoding <- "UTF-8"
    }
    after <- entry$apply(bytes)
    if (!identical(after, bytes)) {
      changed <- c(changed, entry$label)
      bytes <- after
    }
  }
  list(url = string_with_mark_v1(bytes, encoding), changed = changed,
       left = left)
}

# One matcher URL and one note per row under a custom recipe: the reading
# steps first (`whatwg_serialize`, then `remove_dot_segments`, each with its
# own note, the validity note computed on the URL it reads), then the byte
# steps, each changing step's label, then `notice`. A URL `whatwg_serialize`
# cannot parse is passed on as given, and its note says only that step left
# it so, since later steps may still change it. A clause two steps both
# write (the "no authority" one) appears once. NA and empty URLs pass as
# they are, with no note.
custom_matcher_urls_v1 <- function(url, steps, notice) {
  out <- url
  note <- rep(NA_character_, length(url))
  if ("whatwg_serialize" %in% steps) {
    whatwg <- whatwg_matcher_urls_v1(url)
    out <- whatwg$url
    note <- whatwg$note
    note[whatwg$failed] <-
      "not a valid WHATWG URL: whatwg_serialize left it as given"
  }
  for (i in which(!is.na(url) & nzchar(url))) {
    parts <- note[[i]]
    if ("remove_dot_segments" %in% steps) {
      read <- rfc3986_matcher_url_v1(out[[i]])
      out[[i]] <- read$url
      parts <- c(parts, read$note)
    }
    stepped <- url_byte_steps_v1(out[[i]], steps)
    out[[i]] <- stepped$url
    parts <- unlist(strsplit(parts[!is.na(parts)], "; ", fixed = TRUE))
    parts <- unique(c(parts, stepped$changed, stepped$left, notice))
    note[[i]] <- paste(parts, collapse = "; ")
  }
  list(url = out, note = note)
}
